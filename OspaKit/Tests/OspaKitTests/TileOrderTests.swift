import Testing
@testable import OspaKit

@Suite struct TileOrderTests {
    @Test func emptyStorageGivesDefaultOrder() {
        #expect(TileOrder.decode("") == [.temperature, .pH, .chlorine, .redox, .filterPump, .cover, .light])
    }

    @Test func roundTrip() {
        let order: [TileID] = [.light, .filterPump, .temperature, .pH, .chlorine, .redox, .cover]
        #expect(TileOrder.decode(TileOrder.encode(order)) == order)
    }

    @Test func unknownAndDuplicateEntriesAreDroppedMissingOnesAppended() {
        #expect(TileOrder.decode("light,unknown,light,cover") == [.light, .cover, .temperature, .pH, .chlorine, .redox, .filterPump])
    }

    @Test func moveForwardAndBackward() {
        let order = TileOrder.defaultOrder
        #expect(TileOrder.move(.light, onto: .temperature, in: order) == [.light, .temperature, .pH, .chlorine, .redox, .filterPump, .cover])
        #expect(TileOrder.move(.temperature, onto: .redox, in: order) == [.pH, .chlorine, .redox, .temperature, .filterPump, .cover, .light])
        #expect(TileOrder.move(.cover, onto: .cover, in: order) == order)
    }
}
