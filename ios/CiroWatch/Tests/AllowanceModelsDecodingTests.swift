import XCTest
@testable import CiroWatch_Watch_App

nonisolated final class AllowanceModelsDecodingTests: XCTestCase {
    private let summaryJSON = """
    {
      "success": true,
      "message": "Request successful",
      "data": {
        "childId": "665f00000000000000000001", "childName": "Sara", "rev": 42, "currency": "SAR",
        "balanceHalalas": 17500, "spentTodayHalalas": 2500,
        "effectiveDailyLimitHalalas": 5000, "availableTodayHalalas": 2500,
        "spentThisMonthHalalas": 12500, "allowancePaidThisMonthHalalas": 30000,
        "leftThisMonthHalalas": 17500,
        "allowanceWindow": { "from": "2026-11-15", "to": "2026-12-14" },
        "cardStatus": "active",
        "pendingRequest": null,
        "lastResolvedRequest": {
          "id": "r1", "childId": "c1", "childName": "Sara", "amountHalalas": 5000, "currency": "SAR",
          "reason": "food", "source": "watch", "status": "partially_approved",
          "approvedAmountHalalas": 2000, "parentNote": "Use it for lunch",
          "createdAt": "2026-11-18T09:00:00.000Z", "expiresAt": "2026-11-19T09:00:00.000Z",
          "resolvedAt": "2026-11-18T09:05:00Z", "exceedsPerPurchaseMax": true
        },
        "failedPayout": null,
        "limits": { "dailyLimitHalalas": 5000, "perPurchaseMaxHalalas": 3000, "maxRequestHalalas": 50000 },
        "nextDay": { "startsAt": "2026-11-18T21:00:00.000Z", "availableTodayHalalas": 5000 },
        "updatedAt": "2026-11-18T15:04:05.000Z"
      }
    }
    """

    private func decodeSummary(_ json: String) throws -> AllowanceSummary {
        let envelope = try APICoding.decoder().decode(
            APIEnvelope<AllowanceSummary>.self, from: Data(json.utf8))
        return try XCTUnwrap(envelope.data)
    }

    func testDecodesSummaryEnvelope() throws {
        let summary = try decodeSummary(summaryJSON)

        XCTAssertEqual(summary.childName, "Sara")
        XCTAssertEqual(summary.rev, 42)
        XCTAssertEqual(summary.balanceHalalas, 17_500)
        XCTAssertEqual(summary.availableTodayHalalas, 2_500)
        XCTAssertEqual(summary.effectiveDailyLimitHalalas, 5_000)
        XCTAssertEqual(summary.leftThisMonthHalalas, 17_500)
        XCTAssertEqual(summary.allowancePaidThisMonthHalalas, 30_000)
        XCTAssertEqual(summary.cardStatus, .active)
        XCTAssertNil(summary.pendingRequest)
        XCTAssertEqual(summary.limits.maxRequestHalalas, 50_000)
        XCTAssertEqual(summary.nextDay.availableTodayHalalas, 5_000)
        XCTAssertEqual(summary.nextDay.startsAt, APICoding.parseDate("2026-11-18T21:00:00Z"))

        let resolved = try XCTUnwrap(summary.lastResolvedRequest)
        XCTAssertEqual(resolved.status, .partiallyApproved)
        XCTAssertEqual(resolved.approvedAmountHalalas, 2_000)
        XCTAssertEqual(resolved.parentNote, "Use it for lunch")
        XCTAssertNotNil(resolved.resolvedAt, "dates without milliseconds must decode too")
        XCTAssertEqual(summary.statusRequest, resolved)
        XCTAssertTrue(summary.canRequestMore)
    }

    func testUnknownEnumValuesFallBackSafely() throws {
        let json = summaryJSON
            .replacingOccurrences(of: "\"cardStatus\": \"active\"", with: "\"cardStatus\": \"frozen_by_issuer\"")
            .replacingOccurrences(of: "\"status\": \"partially_approved\"", with: "\"status\": \"on_hold\"")
            .replacingOccurrences(of: "\"reason\": \"food\"", with: "\"reason\": \"gift\"")
        let summary = try decodeSummary(json)

        XCTAssertEqual(summary.cardStatus, .inactive)
        XCTAssertEqual(summary.lastResolvedRequest?.status, .unknown)
        XCTAssertEqual(summary.lastResolvedRequest?.reason, .other)
        XCTAssertFalse(summary.canRequestMore)
    }

    func testDecodesTransactionsPageWithNullsAndUnknownValues() throws {
        let json = """
        {
          "success": true, "message": "Request successful",
          "data": {
            "items": [
              { "id": "a", "occurredAt": "2026-11-18T09:12:00.000Z", "kind": "purchase_declined",
                "direction": "none", "amountHalalas": 3000, "currency": "SAR",
                "merchantName": "Toy Store", "category": "gaming", "declineReason": "OVER_DAILY_LIMIT",
                "requestId": null, "payoutId": null, "note": null, "initiator": "child" },
              { "id": "b", "occurredAt": "2026-11-18T08:00:00.000Z", "kind": "allowance_payout",
                "direction": "in", "amountHalalas": 30000, "currency": "SAR",
                "merchantName": null, "category": null, "declineReason": null,
                "requestId": null, "payoutId": "p1", "note": null, "initiator": "system" },
              { "id": "c", "occurredAt": "2026-11-18T07:00:00.000Z", "kind": "brand_new_kind",
                "direction": "sideways", "amountHalalas": 100, "currency": "SAR",
                "declineReason": "SOMETHING_NEW", "initiator": "simulation" }
            ],
            "nextCursor": null
          }
        }
        """
        let envelope = try APICoding.decoder().decode(
            APIEnvelope<Page<AllowanceTransaction>>.self, from: Data(json.utf8))
        let page = try XCTUnwrap(envelope.data)

        XCTAssertNil(page.nextCursor)
        XCTAssertEqual(page.items.count, 3)
        XCTAssertEqual(page.items[0].kind, .purchaseDeclined)
        XCTAssertEqual(page.items[0].direction, .neutral)
        XCTAssertEqual(page.items[0].declineReason, .overDailyLimit)
        XCTAssertEqual(page.items[1].kind, .allowancePayout)
        XCTAssertEqual(page.items[1].direction, .incoming)
        XCTAssertNil(page.items[1].merchantName)
        XCTAssertNil(page.items[1].declineReason)
        XCTAssertEqual(page.items[2].kind, .unknown)
        XCTAssertEqual(page.items[2].direction, .neutral)
        XCTAssertEqual(page.items[2].declineReason, .unknown)
    }

    func testErrorEnvelopeCarriesCodeAndPendingRequest() throws {
        let body = Data("""
        { "success": false, "error": "REQUEST_ALREADY_PENDING", "message": "You already have a request",
          "statusCode": 409,
          "data": { "pending": { "id": "r9", "amountHalalas": 1000, "reason": "school", "source": "phone",
                                 "status": "pending", "approvedAmountHalalas": null, "parentNote": null,
                                 "createdAt": "2026-11-18T09:00:00.000Z", "expiresAt": "2026-11-19T09:00:00.000Z",
                                 "resolvedAt": null } } }
        """.utf8)

        let parsed = try XCTUnwrap(APIErrorBody.decode(body))
        XCTAssertEqual(parsed.error, "REQUEST_ALREADY_PENDING")

        let error = AllowanceServiceError(.server(
            statusCode: 409, code: "REQUEST_ALREADY_PENDING", message: parsed.message, body: body))
        guard case .requestAlreadyPending(let pending) = error else {
            return XCTFail("expected requestAlreadyPending, got \(error)")
        }
        XCTAssertEqual(pending?.id, "r9")
        XCTAssertEqual(pending?.amountHalalas, 1_000)
    }

    func testValidationErrorMessageArrayAndSignedOutMapping() throws {
        let body = Data(#"{"success":false,"error":"Bad Request","message":["a","b"],"statusCode":400}"#.utf8)
        XCTAssertEqual(APIErrorBody.decode(body)?.message, "a\nb")

        let notLinked = AllowanceServiceError(.server(
            statusCode: 404, code: "NOT_A_LINKED_CHILD", message: "", body: Data()))
        XCTAssertEqual(notLinked, .signedOut)
        XCTAssertEqual(AllowanceServiceError(.notSignedIn), .signedOut)
        XCTAssertEqual(AllowanceServiceError(.offline), .offline)
    }

    func testSnapshotRoundTripAndNextDayProjection() throws {
        let summary = try decodeSummary(summaryJSON)
        let data = try APICoding.encoder().encode(summary)
        let decoded = try APICoding.decoder().decode(AllowanceSummary.self, from: data)
        XCTAssertEqual(decoded, summary)

        let beforeReset = summary.nextDay.startsAt.addingTimeInterval(-1)
        XCTAssertEqual(summary.projected(to: beforeReset), summary)

        let afterReset = summary.projected(to: summary.nextDay.startsAt)
        XCTAssertEqual(afterReset.availableTodayHalalas, 5_000)
        XCTAssertEqual(afterReset.effectiveDailyLimitHalalas, summary.limits.dailyLimitHalalas)
        XCTAssertEqual(afterReset.balanceHalalas, summary.balanceHalalas)
    }

    func testHasSameContentIgnoresFetchTime() throws {
        let summary = try decodeSummary(summaryJSON)
        var refetched = summary
        refetched.updatedAt = summary.updatedAt.addingTimeInterval(60)
        XCTAssertTrue(summary.hasSameContent(as: refetched))

        refetched.availableTodayHalalas -= 1
        XCTAssertFalse(summary.hasSameContent(as: refetched))
    }
}
