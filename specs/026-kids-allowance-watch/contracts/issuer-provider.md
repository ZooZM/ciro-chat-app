# IssuerProvider Contract (026)

**Location**: `../chat-app-backend/src/modules/cards/issuer/issuer-provider.ts`
**Pattern**: the same as `reels/moderation/moderation-provider.ts`: a DI symbol plus a `useFactory` that picks the implementation from env.
**Env**: `ISSUER_PROVIDER` — Joi `.valid('stub').default('stub')`. The NymCard feature adds `'nymcard'` together with its adapter and webhook route.

```ts
export const ISSUER_PROVIDER = Symbol('ISSUER_PROVIDER');

export type IssuerName = 'stub' | 'nymcard';

export interface IssuedCard {
  cardRef: string;          // provider's card id; unique per provider
  last4: string;
}

/** Normalized inbound events. Amounts are integer halalas; currency is always 'SAR' here. */
export type IssuerEvent =
  | {
      kind: 'authorization_request';
      issuerTxnId: string;            // idempotency: unique (provider, issuerTxnId)
      cardRef: string;
      amountHalalas: number;
      merchantName: string;
      category?: SpendingCategory;    // stub supplies it directly
      mcc?: string;                   // real issuers; mapped by categoryFromMcc()
      occurredAt: Date;
    }
  | { kind: 'clearing';  issuerTxnId: string; authIssuerTxnId: string; amountHalalas: number; occurredAt: Date }
  | { kind: 'reversal';  issuerTxnId: string; authIssuerTxnId: string; amountHalalas: number; occurredAt: Date }
  | {
      kind: 'refund';
      issuerTxnId: string;
      cardRef: string;
      originalIssuerTxnId: string;    // the approved authorization being refunded
      amountHalalas: number;
      merchantName: string;
      occurredAt: Date;
    }
  | { kind: 'card_status'; cardRef: string; status: 'active' | 'frozen' | 'terminated'; occurredAt: Date };

export interface AuthorizationDecisionResult {
  approved: boolean;
  declineReason?: DeclineReason;      // see data-model.md §1.6
  transactionId: string;              // our card_transactions._id
}

export interface IssuerProvider {
  readonly name: IssuerName;

  // ── Outbound card management. Our DB is the source of truth for decisions;
  //    these keep the issuer in sync (defence in depth). Called AFTER commit,
  //    retried through BullMQ job `card-sync:{cardId}:{op}` on failure.
  issueCard(input: { childUserId: string; displayName: string }): Promise<IssuedCard>;
  freezeCard(cardRef: string): Promise<void>;
  unfreezeCard(cardRef: string): Promise<void>;
  terminateCard(cardRef: string): Promise<void>;

  // ── Inbound. MUST verify the signature and throw UnauthorizedException on
  //    mismatch. MUST NOT touch the DB (pure parse + verify).
  parseWebhook(headers: Record<string, string | string[] | undefined>, rawBody: Buffer): IssuerEvent;

  /** Provider-specific synchronous reply body for an authorization_request webhook. */
  formatAuthorizationResponse(result: AuthorizationDecisionResult, event: Extract<IssuerEvent, { kind: 'authorization_request' }>): unknown;
}
```

## Domain side (provider-agnostic)

```ts
@Injectable()
export class CardEventsService {
  /** Single entry point for issuer webhooks (later) and the dev simulator (now). */
  handle(event: IssuerEvent, source: 'issuer' | 'simulation'): Promise<CardEventOutcome>;
}
```

| Event | Handler | Budget / failure policy |
|---|---|---|
| `authorization_request` | `CardAuthorizationService.authorize()`: pure `decideAuthorization()` → Redis Lua reservation → Mongo transaction (research R3) | Hard 1,500 ms timeout. On timeout or infra error: record and return a decline with `SERVICE_UNAVAILABLE` (fail-closed). |
| `clearing` | `settle()`: same amount → mark `settled`; different amount → `clearing_adjustment` entry | Throw → issuer retries (webhook 5xx) |
| `reversal` | `reverse()`: credit back; same-day counter release | Idempotent on `issuerTxnId` |
| `refund` | `refund()`: guarded `refundedHalalas` `$inc`; credit the child, or the **former parent** if unlinked (edge case) | `409 REFUND_EXCEEDS_REMAINING` |
| `card_status` | Reconcile our `cards.status` if the issuer froze or terminated on its side; log it | — |

## Stub provider (`stub-issuer.provider.ts`)

- `issueCard` → `{ cardRef: 'stub_' + randomUUID(), last4: <4 random digits> }`
- `freezeCard` / `unfreezeCard` / `terminateCard` → resolve immediately
- `parseWebhook` → throws `NotImplementedException`. The stub has no webhooks; the simulator calls `CardEventsService.handle()` directly.
- `formatAuthorizationResponse` → returns `result` unchanged

The simulator builds events with `issuerTxnId = 'sim_' + randomUUID()` and `source: 'simulation'`, so simulated and real purchases share every rule and record (FR-060).

## Unit-test obligations

- `decide-authorization.spec.ts`: every US2 scenario plus FR-040 ordering when several rules fail at once; exact-limit approve; one-halala-over decline; limit lowered below spent.
- `card-authorization.service.spec.ts`: Redis MISS → rebuild → retry; Mongo `$gte` guard failure → compensation (`DECRBY` exactly once even if called twice); timeout → `SERVICE_UNAVAILABLE` with no ledger entry.
- `card-events.e2e-spec.ts` (`MongoMemoryReplSet` + the live Redis at `REDIS_URL`, as `reels.e2e-spec.ts` already does; CI's `deploy.yml` provides `redis:7-alpine`; keys are prefixed per test run and flushed in `afterAll`): 2 × 30.00 at the same moment with 40.00 available → exactly one approved (US2-7).
