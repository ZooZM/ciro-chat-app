# Feature Specification: Kids Allowance with Apple Watch Companion

**Feature Branch**: `026-kids-allowance-watch`  
**Created**: 2026-11-18  
**Status**: Draft  
**Input**: User description: "Kids Allowance with Apple Watch companion. Ciro parents can give their children (minors who have their own iPhone paired with an Apple Watch) a monthly allowance with spending limits. The child sees and uses the allowance from the phone and the watch. The parent experience lives inside the existing Ciro wallet section." (Full description includes actors, parent and child capabilities, business rules, out-of-scope items and success criteria. All of it is reflected below.)

## Definitions

These terms are used throughout the spec and have exactly these meanings:

- **Ciro day**: a calendar day in Asia/Riyadh time, from 00:00:00 to 23:59:59. Every "today" in this spec is the current Ciro day, whatever time zone the parent's or child's devices are set to.
- **Allowance month**: the period from one payout day up to the day before the next payout day. For a child with no allowance set, "this month" means the current calendar month in Asia/Riyadh time.
- **Child balance**: the money held for the child, which they can spend. It equals the sum of all recorded money movements into and out of the child's balance.
- **Spent today**: the total of the child's approved purchases on the current Ciro day, minus refunds on the same Ciro day for purchases made that same day.
- **Effective daily limit**: the daily spending limit the parent set, plus the total of requests the parent approved on the current Ciro day.
- **Available today**: `max(0, min(effective daily limit − spent today, child balance))`. It is never negative.
- **Left of this month's allowance**: `max(0, allowance paid in the current allowance month − net amount spent in the current allowance month)`. "Net amount spent" means approved purchases minus refunds. If no allowance was paid this month, it is 0.
- **Card**: the child's spending card. In this feature it is a simulated card. Purchases and refunds are submitted through a simulation tool (see FR-060).

## Clarifications

### Session 2026-11-18

- Q: Where should the shared Ciro wallet live once it is extracted from the Ciro Fuel backend? → A: As a module inside the Ciro app backend, not a separate service. Ciro Fuel switches to this same module, and Ciro Fuel's own wallet is deleted once its balances and records have been moved over.
- Q: Where do testers trigger simulated purchases, refunds, simultaneous purchases and parent top-ups? → A: On a hidden test screen inside the Ciro app that exists only in non-production builds.
- Q: Should there be a limit on how often a child can ask for money, beyond one waiting request at a time? → A: No limit. Once the previous request is answered, expires or is cancelled, the child can send a new one straight away.
- Q: Should the child get notifications about their own purchases? → A: Only for declined purchases, with the reason, on both phone and watch. Approved purchases don't trigger a notification to the child. (Refined below: notifications reach the watch through watchOS mirroring.)

### Analysis remediation 2026-11-18

These decisions were made while resolving the `/speckit-analyze` findings. Each one can still be changed.

- Q: Are Android phones in scope? → A: Yes, for the phone flows of parents and children. Only watches other than Apple Watch are out of scope. Request notifications have Approve and Decline buttons on iPhone. On Android, tapping the notification opens the request, with both choices one tap away.
- Q: Must the child's watch show notification banners on its own? → A: No. Visible notifications go to the child's phone, and watchOS mirrors them to the watch when the iPhone is locked and the watch is worn. When the phone is off or out of range, the watch still updates its figures and complication, but shows no banner.
- Q: Must the server check that the parent passed the biometric or passcode step? → A: No. It is a check inside the parent's app. The server relies on the signed-in session and the ownership rules (FR-007).
- Q: A parent sets the allowance amount to 0 and later turns it back on. When is the first payout? → A: The same as a new set-up: on the next payout day that has not passed yet. Nothing is prorated.
- Q: What if a payout still can't run after the same-morning retries because of a system problem? → A: It is recorded as failed with the reason "Service unavailable". The parent is notified with "Pay now", without any mention of insufficient funds, and Ciro operations is alerted.
- Q: How do ledger mismatches reach Ciro operations? → A: The daily check raises an operations alert.
- Q: What does a purchase on an unlinked child's card show? → A: It is declined with the reason "Card inactive", which is checked before every other rule.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Parent links a child and sets their allowance and limits (Priority: P1)

A parent opens the Ciro wallet section and chooses to add a child. The app shows a one-time QR code. The child has already signed up for Ciro on their own iPhone with their own phone number. The child scans the code and sees the parent's name, then confirms. The parent sees the child's name and confirms too. The child now appears in the parent's list of children. The parent sets the monthly allowance amount and payout day, the daily spending limit, the maximum amount per purchase, and the blocked spending categories.

**Why this priority**: Nothing else in the feature works until a parent and child are linked and limits exist. This is the base of the MVP.

**Independent Test**: Using one parent account and one child account, link them with the QR code, set every setting, and check that the child's app shows its allowance view with the configured limits (read-only). No money movement is needed.

**Acceptance Scenarios**:

1. **Given** a parent is in the wallet section, **When** they choose "Add child", **Then** a one-time QR code is shown with a visible countdown until it expires.
2. **Given** a valid, unused, unexpired code, **When** a signed-in Ciro account that is not already linked scans it and confirms, and the parent then confirms, **Then** the two accounts are linked and the child appears in the parent's children list.
3. **Given** a code that was already used or has expired, **When** anyone scans it, **Then** linking is refused with a clear message and no link is created.
4. **Given** a linked child, **When** the parent saves an allowance amount, payout day, daily limit, per-purchase maximum and blocked categories, **Then** the settings are saved and the child sees the updated limits (read-only) within 5 seconds while their app is open.
5. **Given** a linked child, **When** the child tries to change any limit or setting, **Then** no control for doing so exists, and any attempt to change one is rejected.
6. **Given** the parent enters a per-purchase maximum higher than the daily limit, **When** they try to save, **Then** saving is blocked with an explanation.

---

### User Story 2 - Child makes purchases within the limits (Priority: P1)

The child pays with their card (simulated in this feature). Each purchase is approved only if it passes every rule: the card is active, the category is not blocked, the amount is within the per-purchase maximum, and the amount is within what is available today. Otherwise the purchase is declined, and the reason is recorded and shown to the child and to the parent. Refunds put money back on the child's balance.

**Why this priority**: Enforcing the spending rules is the main promise to parents. Together with Story 1 it is a usable MVP, with money added through Story 6.

**Independent Test**: Seed a linked child with a balance and limits. Submit simulated purchases that hit each rule, including two purchases at the same moment. Check approvals, decline reasons, the balance, spent today, and available today.

**Acceptance Scenarios**:

1. **Given** balance 200.00, daily limit 50.00, per-purchase max 30.00, spent today 0.00 and the card active, **When** a 25.00 purchase in an allowed category arrives, **Then** it is approved, the balance becomes 175.00, spent today becomes 25.00 and available today becomes 25.00.
2. **Given** the same child after that purchase, **When** a 30.00 purchase arrives, **Then** it is declined with reason "Over daily limit" and nothing changes.
3. **Given** a per-purchase max of 30.00, **When** a 30.01 purchase arrives, **Then** it is declined with reason "Over per-purchase limit".
4. **Given** the card is paused, **When** any purchase arrives, **Then** it is declined with reason "Card paused".
5. **Given** a category the parent blocked, **When** a purchase in that category arrives, **Then** it is declined with reason "Blocked category".
6. **Given** balance 10.00 and available today 10.00, **When** a 10.01 purchase arrives, **Then** it is declined with reason "Insufficient balance".
7. **Given** available today 40.00, **When** two 30.00 purchases arrive at the same moment, **Then** exactly one is approved and the other is declined. Spent today never goes above the effective daily limit and the balance never goes below 0.00.
8. **Given** an approved 25.00 purchase earlier today, **When** a 25.00 refund for it arrives, **Then** the balance goes up by 25.00 and spent today goes down by 25.00.
9. **Given** a purchase is declined, **When** the child or parent opens the transaction list, **Then** the declined purchase appears with its amount, merchant, time and reason.
10. **Given** a purchase is declined, **When** the decline is recorded, **Then** the child gets a notification on the phone showing the merchant, amount and reason, which reaches the watch as described in FR-075. **Given** a purchase is approved, **Then** the child gets no notification.

---

### User Story 3 - Monthly allowance is paid automatically (Priority: P2)

On the payout day, the monthly allowance moves from the parent's wallet to the child's balance. Both the parent and the child are notified. If the parent's wallet does not have enough money, nothing moves, the parent is notified, and they can pay it later with one action.

**Why this priority**: The automatic allowance is the feature's headline. Money can still reach the child through manual top-ups (Story 6), so it ranks just below the purchase rules.

**Independent Test**: Set a payout day of today for a child, run the payout, and check both balances and both notifications. Repeat with too little money in the parent's wallet.

**Acceptance Scenarios**:

1. **Given** a 300.00 allowance with payout day 15 and a parent wallet balance of 1,000.00, **When** the 15th arrives, **Then** 300.00 moves to the child's balance, the parent's wallet drops by 300.00, both movements are recorded, and both parent and child are notified.
2. **Given** a parent wallet balance of 200.00 and an allowance of 300.00, **When** the payout runs, **Then** no money moves, the payout is recorded as failed with reason "Insufficient funds", and the parent is notified with a "Pay now" option.
3. **Given** a failed payout, **When** the parent adds funds and taps "Pay now" before the next payout day, **Then** the allowance is paid once and the child is notified.
4. **Given** payout day 31, **When** the month has fewer than 31 days, **Then** the payout happens on that month's last day.
5. **Given** a parent wallet balance lower than the next day's allowance, **When** the day before payout arrives, **Then** the parent gets a reminder.
6. **Given** any month, **When** payouts run, **Then** a child never receives more than one scheduled allowance payout in that calendar month, even if the payout day was changed.
7. **Given** a child with 40.00 unspent at the end of the allowance month and an allowance of 300.00, **When** the next payout succeeds, **Then** the child balance becomes 340.00 and left of this month's allowance shows 300.00.

---

### User Story 4 - Child checks their money on phone and watch (Priority: P2)

The child opens Ciro on their iPhone or the companion app on their Apple Watch. They see three figures: how much they can spend today, what is left of this month's allowance, and their card balance. They also see their transactions, including declined ones with the reason. A watch-face complication shows what they can spend today.

**Why this priority**: Children need to know what they can spend before they pay. The watch makes this possible at the till without taking out the phone.

**Independent Test**: With a seeded child account, compare the three figures and the transaction list on phone and watch against expected values. Make a simulated purchase and check that both screens and the complication update.

**Acceptance Scenarios**:

1. **Given** a linked child with a balance, **When** they open the allowance view on phone or watch, **Then** they see available today, left of this month's allowance, and child balance, all in SAR with 2 decimals.
2. **Given** the watch app is open, **When** a purchase is approved or declined, **Then** the figures and transaction list update within 5 seconds.
3. **Given** the child added the complication to their watch face, **When** a purchase changes available today, **Then** the complication shows the new figure the next time the watch allows a refresh.
4. **Given** it is 00:00 Asia/Riyadh, **When** the new Ciro day starts, **Then** available today resets according to the definition, and within 5 minutes the complication no longer shows the previous day's figure.
5. **Given** the watch has no connection, **When** the child opens the watch app, **Then** it shows the last known figures with the time they were last updated.

---

### User Story 5 - Child asks for more money and the parent answers (Priority: P2)

The child asks for more money from the phone or the watch. They choose an amount and a reason (food, transport, school, other) without typing. The parent gets a notification and can approve the full amount, approve a smaller amount, or decline, with an optional short note. Approving adds the money to the child's balance and raises today's daily limit by the same amount, for today only. The child is notified of the answer.

**Why this priority**: This covers real situations the fixed limits do not, and it is the main reason for the watch flow. It sits on top of Stories 1 to 4.

**Independent Test**: From a seeded child's watch, send a request without the phone. Approve it from the parent's notification. Check the balance, effective daily limit, and notifications. Repeat for a partial approval and a decline.

**Acceptance Scenarios**:

1. **Given** a child with no pending request, **When** they pick an amount from presets or by adjusting it on the watch, pick a reason, and confirm, **Then** the request is sent without any typing and the parent is notified.
2. **Given** a child already has a pending request, **When** they try to make another, **Then** they are shown the pending one and cannot send a second.
3. **Given** a pending request for 50.00 and a daily limit of 40.00, **When** the parent approves it in full from the notification, **Then** 50.00 moves from the parent's wallet to the child's balance, today's effective daily limit becomes 90.00, and the child is notified.
4. **Given** a pending request for 50.00, **When** the parent approves 20.00 with the note "Use it for lunch", **Then** 20.00 moves, today's effective daily limit goes up by 20.00, and the child sees the amount and the note.
5. **Given** a pending request, **When** the parent declines it, **Then** no money moves, nothing changes, and the child is notified (with the note if there is one).
6. **Given** a request approved today, **When** the next Ciro day starts, **Then** the effective daily limit goes back to the configured daily limit. The approved money stays on the child's balance.
7. **Given** the parent's wallet has less than the amount being approved, **When** the parent tries to approve, **Then** the approval fails with a clear message and the request stays pending.
8. **Given** a request nobody has answered for 24 hours, **When** that time passes, **Then** the request expires, the child is notified, and the child can send a new one.

---

### User Story 6 - Parent manages money and the card directly (Priority: P2)

At any time, the parent can add money to a child's balance from their wallet, pull unspent money back to their wallet, and pause or resume the child's card instantly.

**Why this priority**: Manual top-ups are the quickest way to fund a child, and pausing is the parent's safety control, for example when a phone is lost.

**Independent Test**: For a linked child, add money, pull some back, pause the card, try a purchase, resume the card, and try again. Check balances, movement records and decline reasons.

**Acceptance Scenarios**:

1. **Given** a parent wallet balance of 500.00, **When** the parent adds 100.00 to a child, **Then** the parent's wallet drops by 100.00, the child's balance rises by 100.00, and the child is notified.
2. **Given** a child balance of 80.00, **When** the parent pulls back 50.00, **Then** the child's balance becomes 30.00, the parent's wallet rises by 50.00, and the child is notified.
3. **Given** a child balance of 80.00, **When** the parent tries to pull back 80.01, **Then** the action is refused.
4. **Given** an active card, **When** the parent pauses it, **Then** every purchase after that is declined with "Card paused" until the parent resumes it, and the child is notified of both the pause and the resume.

---

### User Story 7 - Parent monitors spending and gets purchase notifications (Priority: P3)

For each child, the parent sees the balance, spent today, spent this month, and every transaction, including declined purchases with the reason. The parent gets a notification for each purchase, and can turn these off for each child. Notifications about requests are always sent.

**Why this priority**: Oversight is valuable, but the limits already protect the parent. This adds visibility on top.

**Independent Test**: Make simulated purchases (approved and declined) for two children. Check the parent's per-child figures and lists. Turn off purchase notifications for one child and confirm only the other child's purchases trigger notifications.

**Acceptance Scenarios**:

1. **Given** a parent with two children, **When** they open the children list in the wallet section, **Then** each child shows their balance and spent today.
2. **Given** a child's detail view is open, **When** a purchase happens, **Then** the balance, spent today, spent this month and transaction list update within 5 seconds.
3. **Given** purchase notifications are on for a child, **When** that child makes a purchase (approved or declined), **Then** the parent gets a notification with the amount, merchant and result.
4. **Given** purchase notifications are off for a child, **When** that child makes a purchase, **Then** no purchase notification is sent, but the purchase still appears in the app.
5. **Given** purchase notifications are off, **When** the child sends a request, **Then** the parent is still notified.

---

### User Story 8 - Parent unlinks a child (Priority: P3)

The parent can unlink a child. The child's remaining balance goes back to the parent's wallet, any pending request is cancelled, and the card stops working.

**Why this priority**: This is needed for completeness and for correcting mistakes, but it is rare.

**Independent Test**: Unlink a child who has a balance and a pending request. Check that the balance returns to the parent, the request is cancelled, purchases are declined, and the child's app leaves the allowance view.

**Acceptance Scenarios**:

1. **Given** a linked child with balance 45.50 and a pending request, **When** the parent confirms unlinking, **Then** 45.50 moves to the parent's wallet, the request is cancelled, the card is deactivated, and the child is notified.
2. **Given** an unlinked former child, **When** they open Ciro, **Then** the allowance view is gone and they can be linked again with a new QR code.
3. **Given** an unlinked child, **When** someone looks up their past money movements for audit, **Then** all of them are still recorded and unchanged.

---

### Edge Cases

- **Linking**:
  - **Wrong account scans the code**: a parent scans their own code, or an account that is already a child (of this parent or another) scans it, or an account that is itself a parent of linked children scans it. Linking is refused with a specific message.
  - **Account is in use elsewhere**: an account that is linked as a child cannot add children of its own. An account that has linked children cannot be linked as a child.
  - **Parent doesn't confirm**: the code expires (10 minutes) while the child is waiting for the parent. No link is created and the child is told to scan a new code.
- **Day boundary**:
  - **Purchases around midnight**: a purchase at 23:59:59 Asia/Riyadh counts toward that day. A purchase at 00:00:00 counts toward the new day.
  - **Child in another time zone**: when the child travels, the daily reset still happens at 00:00 Asia/Riyadh, and the app shows the reset time in the child's local time.
- **Limit changes**:
  - **Parent lowers the daily limit below spent today**: available today becomes 0.00. No past purchase is reversed.
  - **New allowance amount mid-month**: the new amount applies from the next payout.
  - **New payout day**: it takes effect without causing two payouts or skipping a payout in any calendar month.
  - **First payout**: if the allowance is set up, or turned back on after being 0, after this month's payout time, the first payout happens on the next payout day. Nothing is prorated.
- **Concurrency**:
  - **Pull-back during a purchase**: the parent pulls money back while a purchase is being checked. The two are handled one after the other, and the balance never goes below 0.00.
  - **Approval during a purchase**: the parent approves a request while a purchase is being checked. The purchase is evaluated either entirely before or entirely after the approval.
- **Requests**:
  - **Approval crosses midnight**: the child sent the request before midnight and the parent approves it after midnight. The limit increase applies to the Ciro day of the approval.
  - **Pause and resume**: pausing the card does not cancel a pending request. Approving while paused adds the money, which can be spent after the card is resumed.
  - **Child cancels**: the child can cancel their own pending request before the parent answers.
  - **Request larger than the per-purchase maximum**: approving it raises the daily limit only. The per-purchase maximum still applies to each purchase, and the approval screen warns the parent about this.
- **Refunds**:
  - **Refund too large**: a refund larger than the original purchase (or than what is left to refund on it) is rejected.
  - **Partial refunds**: partial refunds are allowed.
  - **Refund while paused**: a refund on a paused card is still credited.
  - **Refund after unlinking**: it is credited to the former parent's wallet.
  - **Refund on a later day**: it goes to the balance but does not change that earlier day's spent today.
- **Amounts**:
  - **Invalid amounts**: amounts with more than 2 decimals, or zero or negative amounts, are rejected wherever amounts are entered or submitted.
  - **Exact limit**: a purchase exactly equal to available today is approved and leaves 0.00.
- **System problems**:
  - **Purchase can't be checked**: the purchase is declined with the reason "Service unavailable". No money moves, and the child and parent see the reason.
  - **Payout during a system problem**: the payout is tried again later the same morning. If it still can't run, it is recorded as failed with the reason "Service unavailable", the parent is notified with "Pay now", and Ciro operations is alerted. The parent is never told their funds were insufficient.
- **Connectivity and notifications**:
  - **Watch can't send a request**: the watch has no connection and the phone is not reachable. The request is not sent, and the watch says so clearly. Requests are never queued silently.
  - **Notification after the request was answered**: the parent answers from one device after the request was already answered elsewhere, or after it expired or was cancelled. The second answer is rejected and the parent sees the current state.
- **Account lifecycle**:
  - **Child deletes their account while linked**: treated as unlinking, and the balance returns to the parent.
  - **Parent closes their account**: they must unlink all children first. Each child's balance returns to the parent's wallet as part of unlinking.
  - Ciro has no account-deletion flow yet. This feature provides the unlinking step that flow must call. Connecting the two is part of the account-deletion work.

## Requirements *(mandatory)*

### Functional Requirements

**Linking and roles**

- **FR-001**: Parents MUST be able to start "Add child" from the existing Ciro wallet section. This shows a one-time linking QR code that expires 10 minutes after it is shown and becomes invalid once used.
- **FR-002**: A child MUST be able to scan the parent's code from their own signed-in Ciro account, which they signed up for with their own phone number. Before confirming, the child MUST see the parent's display name.
- **FR-003**: The parent MUST confirm the link after seeing the child's display name and phone number. Only after both have confirmed is the link created.
- **FR-004**: A child MUST be linked to at most one parent at a time. A linked child MUST NOT be able to add children. An account with linked children MUST NOT be able to be linked as a child.
- **FR-005**: A parent MUST be able to link up to 10 children and see them all in a children list inside the wallet section.
- **FR-006**: A parent MUST be able to unlink a child after an explicit confirmation step. Unlinking MUST, as one action:
  - move the child's whole balance to the parent's wallet
  - cancel any pending request
  - deactivate the card
  - notify the child
- **FR-007**: Only the linked parent MUST be able to view or change a child's allowance settings, balance controls or card status. The child MUST be able to see their own settings but MUST NOT be able to change them.
- **FR-008**: While linked, the child's account MUST NOT be able to send money to or receive money from anyone else. Money can only enter the child's balance from:
  - the parent (allowance payouts, top-ups and approved requests)
  - refunds

  Money can only leave through purchases, parent pull-backs and unlinking.

**Settings**

- **FR-010**: For each child, the parent MUST be able to set:
  - the monthly allowance amount (0.00 or more)
  - the payout day (1–31)
  - the daily spending limit (more than 0.00)
  - the maximum amount per purchase (more than 0.00, and not above the daily limit)
  - the blocked spending categories
- **FR-011**: The system MUST offer a fixed list of spending categories: food & dining, groceries, transport, entertainment, gaming, shopping, online purchases, education, health. Some categories MUST always be blocked for children and cannot be unblocked: gambling, alcohol & tobacco, adult content.
- **FR-012**: Changes to the daily limit, per-purchase maximum, blocked categories and card status MUST take effect for the next purchase checked after the change is saved. Changes to the allowance amount MUST take effect from the next payout.
- **FR-013**: The parent MUST be able to turn purchase notifications on or off for each child. The default is on.
- **FR-014**: Before any action that moves money or changes a child's settings, the system MUST ask the parent to confirm their identity using their device's unlock method (biometrics or passcode). This check happens in the parent's app. The server does not require proof of it, and relies on the parent's signed-in session and the ownership rules in FR-007.

**Money and records**

- **FR-020**: All amounts MUST be in SAR with exactly 2 decimal places (halala precision). Calculations MUST be exact, with no rounding drift. Input with more than 2 decimals MUST be rejected.
- **FR-021**: Every money movement MUST be recorded permanently. This covers payouts, top-ups, pull-backs, approved requests, purchases, refunds and unlink returns. Each record MUST include:
  - the amount and type
  - where the money came from and where it went
  - who started it (parent, child, system or simulation)
  - the time
  - a link to the related request or purchase, where there is one

  Records MUST never be edited or deleted. Corrections MUST be made only by adding new, opposite movements.
- **FR-022**: Each child's balance and each parent's wallet balance MUST always equal the sum of its recorded movements. Any mismatch MUST be detected within 24 hours and MUST raise an alert to Ciro operations.
- **FR-023**: Every movement between the parent's wallet and a child's balance MUST be all-or-nothing. Money is never taken from one side without being added to the other.
- **FR-024**: The parent's wallet MUST be a real, recorded balance held in a single **shared Ciro wallet**. That wallet is the one place where every money movement in the Ciro app is recorded. Child balances MUST live in the same shared wallet. Ciro already has a Ciro Fuel wallet module inside the Ciro app backend. It stores balances, but its money operations were never built and nothing uses it. This feature MUST replace it with the shared wallet module, which any part of the app can use. The Ciro app and Ciro Fuel MUST both use this one module, and neither may keep its own separate copy of balances.
- **FR-025**: Every balance already stored in the Ciro Fuel wallet MUST be moved into the shared wallet, with no loss and no changed amounts. The old Ciro Fuel wallet module MUST be deleted only after the moved balances have been checked against the originals and found identical. Ciro Fuel has no money flows today. Any Ciro Fuel money flow built later MUST use the shared wallet module.
- **FR-026**: The parent's wallet balance shown in the Ciro wallet section MUST come from the shared wallet, not from mock data.

**Allowance payout**

- **FR-030**: On each child's payout day, the system MUST attempt the monthly allowance payout no later than 07:00 Asia/Riyadh. If the payout day does not exist in that month, the payout MUST happen on the month's last day.
- **FR-031**: If the parent's wallet has less than the full allowance, the payout MUST NOT move any money (no partial payouts). The payout MUST be recorded as failed with the reason, and the parent MUST be notified with a "Pay now" action.
- **FR-032**: A failed payout MUST stay payable through "Pay now" until the next payout day. The system MUST NOT retry it automatically.
- **FR-033**: When the parent's wallet balance is below the allowance due the next day, the system MUST send the parent a reminder the day before.
- **FR-034**: A child MUST receive at most one scheduled allowance payout per calendar month.
- **FR-035**: When an allowance is paid, the child MUST be notified, and so must the parent.
- **FR-036**: Unused allowance at the end of an allowance month MUST stay on the child's balance and carry over to the next month. Nothing goes back to the parent automatically. The parent can still pull money back by hand at any time (FR-058). At each payout, "left of this month's allowance" starts again from the new allowance amount.

**Purchases (simulated)**

- **FR-040**: The system MUST check each purchase against these rules, in this order, and decline it with the first reason that applies:
  1. card inactive (the child was unlinked) → "Card inactive"
  2. card paused → "Card paused"
  3. blocked category → "Blocked category"
  4. amount over the per-purchase maximum → "Over per-purchase limit"
  5. amount over (effective daily limit − spent today) → "Over daily limit"
  6. amount over the child balance → "Insufficient balance"

  If the purchase can't be checked at all because of a system problem, it MUST be declined with "Service unavailable".
- **FR-041**: A purchase that passes every rule MUST be approved, take the amount off the child balance, and count toward spent today, all at once.
- **FR-042**: Each child's purchases, refunds, pull-backs and approvals MUST be applied one at a time. Two simultaneous purchases MUST NOT together exceed any limit or the balance.
- **FR-043**: Declined purchases MUST be recorded with merchant, category, amount, time and reason, and shown to both the child and the parent. They are not money movements.
- **FR-044**: A refund MUST add the refunded amount to the child balance. If the original purchase was made on the same Ciro day, the refund MUST also reduce spent today by that amount. Refunds MUST NOT exceed what is left to refund on the original purchase.
- **FR-045**: Spent today and the request-based increase to the daily limit MUST reset at 00:00:00 Asia/Riyadh.

**Requests for more money**

- **FR-050**: A child MUST be able to ask for more money from the phone or the watch by choosing an amount and one reason (food, transport, school, other). On the watch, this MUST need no typing.
- **FR-051**: A child MUST have at most one pending request at a time. The child MUST be able to cancel their pending request. There MUST be no other limit on how often a child can ask: as soon as the previous request is answered, expires or is cancelled, the child can send a new one.
- **FR-052**: A pending request MUST expire 24 hours after it was sent if nobody answers it. The child MUST be notified when it expires.
- **FR-053**: The parent MUST be notified of every request, no matter how purchase notifications are set. On iPhone, the notification MUST let the parent approve the full amount or decline directly. On Android, tapping the notification MUST open the request with "Approve full amount" and "Decline" one tap away. Approving a smaller amount or adding a note MUST be available within one more screen.
- **FR-054**: The parent MUST be able to:
  - approve the full amount
  - approve a smaller amount (more than 0.00 and less than the requested amount)
  - decline

  The parent MUST be able to add an optional note of up to 140 characters.
- **FR-055**: Approving MUST, as one action:
  - move the approved amount from the parent's wallet to the child's balance
  - raise the child's effective daily limit by the same amount for the current Ciro day only

  If the parent's wallet does not have enough, the approval MUST fail with a message and the request MUST stay pending.
- **FR-056**: Each request MUST be answered at most once. Any answer after the first one, or after the request expired or was cancelled, MUST be rejected.
- **FR-057**: The child MUST be notified of each answer (approved amount, declined, note).

**Parent balance controls**

- **FR-058**: A parent MUST be able to add money to a child's balance from their wallet at any time, and pull back any amount up to the child's current balance.
- **FR-059**: A parent MUST be able to pause and resume a child's card. The new status MUST apply to the next purchase checked.

**Simulation**

- **FR-060**: A simulation tool MUST be provided as a hidden test screen inside the Ciro app. It MUST exist only in non-production builds and MUST NOT be reachable in production builds. For a given child's card, it MUST be able to submit:
  - purchases (merchant name, category, amount)
  - refunds against earlier purchases
  - several purchases at the same time

  These MUST go through exactly the same rules and recording as real purchases would.
- **FR-061**: The same test screen MUST be able to add money to a parent's shared-wallet balance (a simulated top-up). The top-up MUST be recorded as a money movement like any other.
- **FR-062**: The simultaneous-purchase option MUST send its purchases at the same moment, not one after another, so that the concurrency rule in FR-042 is really tested.

**Child experience (phone and watch)**

- **FR-070**: On their phone and their paired Apple Watch, the child MUST see:
  - available today
  - left of this month's allowance
  - child balance
  - their transactions, including declined purchases with the reason
  - their pending request and its status
- **FR-071**: On the phone, the child MUST also be able to see their current limits and blocked categories (read-only).
- **FR-072**: The watch MUST offer a watch-face complication that shows available today.
- **FR-073**: The watch MUST let the child send a request without the phone, as long as the watch has its own connection. Without any connection, the watch MUST say the request cannot be sent and MUST NOT queue it.
- **FR-074**: When the watch or phone is offline, it MUST show the last known figures together with the time they were last updated.
- **FR-075**: The child MUST be notified on their phone when:
  - a purchase is declined (with the merchant, amount and decline reason). Approved purchases MUST NOT trigger a notification to the child.
  - a request is answered or expires
  - an allowance is paid
  - the parent adds money or pulls it back
  - the card is paused or resumed

  These notifications reach the watch through watchOS notification mirroring, which shows them on the watch when the iPhone is locked and the watch is worn. When the phone is off or out of range, the watch MUST still update its figures and complication after each of these events, but it does not show a banner.
- **FR-076**: For a linked child, the allowance view MUST replace the standard wallet section in the child's Ciro app.

**Parent experience**

- **FR-080**: For each child, the parent MUST see in the wallet section:
  - the balance
  - spent today
  - spent this month (the current allowance month)
  - available today
  - card status
  - the pending request, if there is one
  - the full transaction list, including declined purchases with reasons, failed payouts, top-ups, pull-backs and request outcomes
- **FR-081**: When purchase notifications are on, the parent MUST get a notification for each purchase (approved or declined), showing the amount, merchant and result.

**Freshness**

- **FR-090**: While the relevant app is open on screen, the child's phone, the child's watch and the parent's app MUST show updated figures within 5 seconds of any purchase, refund, payout, top-up, pull-back, request answer or settings change.
- **FR-091**: Within 5 minutes after 00:00 Asia/Riyadh, the complication MUST show the new day's available today. At other times it MUST update whenever the watch next allows a refresh after a change.

### Key Entities *(include if feature involves data)*

- **Shared Ciro Wallet**: the single, app-wide record of balances and money movements. It is a module in the Ciro app backend that replaces the unused Ciro Fuel wallet module. It holds parent wallet balances, child balances and the balances moved over from the Ciro Fuel wallet. Ciro Fuel uses it and no longer has a wallet of its own.
- **Parent**: an existing Ciro user who owns a wallet and has 0–10 linked children.
- **Child**: an existing Ciro user (a minor) who is linked to exactly one parent. Has a child balance, a card status and allowance settings.
- **Guardian Link**: the relationship between one parent and one child. It records when it was created and confirmed by each side, and its status (active or unlinked, with the unlink time).
- **Linking Code**: a one-time code created by a parent. It has a creation time, an expiry time, and a status (unused, used or expired).
- **Allowance Settings**: the parent-controlled settings for each child:
  - monthly amount and payout day
  - daily limit and per-purchase maximum
  - blocked categories
  - whether purchase notifications are on
- **Child Balance**: the money held for a child. It is derived from money movements and is never edited directly.
- **Money Movement**: a permanent record of money moving between a parent's wallet, a child's balance, or a purchase or refund. It has a type, amount, source, destination, initiator, time, and a link to the related request or purchase.
- **Purchase Attempt**: a simulated card purchase. It has a merchant, category, amount, time, and result (approved, or declined with a reason). Approved attempts have a matching money movement.
- **Refund**: money returned for an earlier approved purchase, which may be partial. Each refund is linked to its purchase.
- **Allowance Payout**: one scheduled payout for one child and one month. It has a status (paid, failed with reason, or paid later through "Pay now"), and a matching money movement when paid.
- **Money Request**: a child's request for more money. It has an amount, reason, creation time, status (pending, approved, partly approved, declined, expired or cancelled), the approved amount, the parent's note, and the time it was answered.
- **Daily Limit Boost**: the extra daily limit from an approved request, tied to a single Ciro day.
- **Spending Category**: one category from the fixed list. Each is either blockable by parents or always blocked.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: After any purchase, the child's watch and the parent's app show the updated figures within 5 seconds while the app is open. This is measured on a 4G/LTE or Wi-Fi connection with a round-trip time to the Ciro backend of 150 ms or less.
- **SC-002**: A child can send a request for more money from the watch in under 15 seconds, with no typing, starting from the watch app's home screen.
- **SC-003**: A parent can approve or decline a request from the notification in 2 taps. Unlocking with biometrics or passcode when the system asks for it is not counted.
- **SC-004**: Across a test run of at least 1,000 simulated purchases, including at least 100 pairs submitted at the same moment, no purchase is approved past any limit or the balance.
- **SC-005**: At every reconciliation check during testing, 100% of child balances and parent wallet balances equal the sum of their recorded money movements, with no differences.
- **SC-006**: 100% of scheduled payouts are either completed on the payout day, or the parent is notified that it failed within 15 minutes of the final attempt. For a system problem, the final attempt is the last same-morning retry.
- **SC-007**: A parent can link a new child, from opening "Add child" to both confirming, in under 2 minutes.
- **SC-008**: A parent can set all allowance settings for a child in under 3 minutes on their first try.
- **SC-009**: 100% of declined purchases show their reason to both the child and the parent.
- **SC-010**: In usability sessions, at least 90% of child participants correctly say how much they can spend today after looking at the watch complication or app for 5 seconds or less.
- **SC-011**: After the migration, 100% of Ciro Fuel wallet balances match their values from before it, as checked by the migration's verification step, and nothing in the Ciro app backend still uses the old Ciro Fuel wallet module.

## Assumptions

- The child already has their own Ciro account, created through the normal Ciro sign-up with their own phone number. This feature does not change sign-up.
- A "minor" means under 18. Ciro's existing minimum age for an account still applies. Identity checks on the child, and what happens when a child turns 18, are out of scope. The parent can unlink at any time.
- The parent experience lives entirely inside the existing Ciro wallet section on the parent's phone (iPhone or Android). Parents don't get an Apple Watch experience in this feature.
- A child on an Android phone can use every phone flow. The watch features need an iPhone paired with an Apple Watch.
- The child's watch is paired with the child's iPhone. Using the watch without the phone needs the watch to have its own connection (Wi-Fi or cellular).
- Watch amount presets are 5, 10, 20 and 50 SAR, plus fine adjustment on the watch. The exact presets can be tuned during design.
- Payouts run early in the morning (FR-030) so that notifications don't arrive in the middle of the night.
- Ciro may set upper limits on allowance, daily limit, per-purchase maximum and request amounts as product configuration. These limits are not part of this spec.
- After unlinking, the former child's allowance screens are removed. All movement records stay permanently for audit and can be retrieved through Ciro support.
- All new screens and notifications are available in the languages the Ciro app already supports, including right-to-left layout.
- Ciro's existing notification capability is used to notify parents and children.
- **Shared wallet scope**: this feature replaces the unused Ciro Fuel wallet module with the shared wallet module, moves its stored balances over, and then deletes the old module. It uses the shared wallet for the parent's wallet balance, child balances and every allowance-related movement.
- **System unavailable**: purchases that can't be checked are declined, because limits must never be broken (FR-040). Payouts blocked by a system problem follow the "Payout during a system problem" edge case.
- The Ciro Fuel wallet module has no money operations, so the shared wallet is built new to meet FR-021–FR-023. Only its stored balances are carried over.

### Out of Scope

- Issuing a real payment card and adding it to Apple Pay. This is a separate future feature with a card-issuing partner. Purchases here are simulated.
- Identity and regulatory onboarding of minors, which comes with real card issuing.
- Watches other than Apple Watch (Wear OS, Samsung and other Android watches). Android phones are in scope for the parent and child phone flows, without a watch.
- Children without their own phone.
- Ciro Fuel features. The exception is FR-024 and FR-025, which are in scope: replacing the Ciro Fuel wallet module with the shared wallet module, moving its stored balances over, and deleting the old module. Ciro Fuel's behavior as users see it does not change.
- More than one guardian per child.
- Peer-to-peer money transfers by child accounts.
- Real bank or card funding of the parent's wallet. Parent top-ups are simulated in this feature (FR-061).
- Moving the other existing wallet flows from spec 025 (send money, receive money, add money) onto the shared wallet. The shared wallet makes this possible as follow-up work.
