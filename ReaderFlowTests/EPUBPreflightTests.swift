@testable import ReaderFlow
import Testing

struct EPUBPreflightTests {
    @Test func allowsTypicalPublicationAtEveryBudgetBoundary() {
        let limits = EPUBPreflightLimits()
        let result = EPUBPreflightResult(
            compressedSizeBytes: limits.maximumCompressedSizeBytes,
            expandedSizeBytes: limits.maximumExpandedSizeBytes,
            xhtmlSizeBytes: limits.maximumXHTMLSizeBytes,
            spineItemCount: limits.maximumSpineItemCount,
            estimatedDomNodeCount: limits.maximumEstimatedDomNodeCount,
            imageCount: limits.maximumImageCount,
            hasRightsManagementFile: false
        )

        #expect(limits.allows(result))
    }

    @Test func rejectsPublicationThatExceedsAnyResourceBudget() {
        let limits = EPUBPreflightLimits()
        let baseline = EPUBPreflightResult(
            compressedSizeBytes: 1,
            expandedSizeBytes: 1,
            xhtmlSizeBytes: 1,
            spineItemCount: 1,
            estimatedDomNodeCount: 1,
            imageCount: 1,
            hasRightsManagementFile: false
        )
        var cases: [EPUBPreflightResult] = []
        var value = baseline
        value.compressedSizeBytes = limits.maximumCompressedSizeBytes + 1
        cases.append(value)
        value = baseline
        value.expandedSizeBytes = limits.maximumExpandedSizeBytes + 1
        cases.append(value)
        value = baseline
        value.xhtmlSizeBytes = limits.maximumXHTMLSizeBytes + 1
        cases.append(value)
        value = baseline
        value.spineItemCount = limits.maximumSpineItemCount + 1
        cases.append(value)
        value = baseline
        value.estimatedDomNodeCount = limits.maximumEstimatedDomNodeCount + 1
        cases.append(value)
        value = baseline
        value.imageCount = limits.maximumImageCount + 1
        cases.append(value)

        #expect(cases.allSatisfy { !limits.allows($0) })
    }
}
