import Foundation
import Testing
@testable import SpaceJugglerCore
import SpaceJugglerProtocol

struct ArbiterTests {
    private func claimant(_ id: Int, pid: Int32 = 0, apps: [String] = [], background: Bool = false,
                          lastFrontUse: Int? = nil) -> Claimant {
        Claimant(id: id, processID: pid == 0 ? Int32(100 + id) : pid, claim: Claim(apps: apps, background: background),
                 connected: id, lastFrontUse: lastFrontUse)
    }

    @Test func frontClaimBeatsBackground() {
        let stagehand = claimant(1, background: true)
        let kugelblitz = claimant(2, apps: ["me.metaebene.Kugelblitz"])
        let decision = Arbiter.decide([stagehand, kugelblitz], frontmostApp: "me.metaebene.Kugelblitz", frontmostProcess: 102)
        #expect(decision == .init(holder: 2, throughFront: true))
    }

    @Test func backgroundWhenNoClaimNamesTheFrontApp() {
        let stagehand = claimant(1, background: true)
        let shuttle = claimant(2, apps: ["com.cockos.reaper"])
        #expect(Arbiter.decide([stagehand, shuttle], frontmostApp: "com.apple.Safari", frontmostProcess: 7)
            == .init(holder: 1, throughFront: false))
    }

    @Test func nobodyWithoutMatchingClaim() {
        let shuttle = claimant(1, apps: ["com.cockos.reaper"])
        #expect(Arbiter.decide([shuttle], frontmostApp: "com.apple.Safari", frontmostProcess: 7).holder == nil)
        #expect(Arbiter.decide([], frontmostApp: nil, frontmostProcess: nil).holder == nil)
    }

    /// Space Glider steers Kugelblitz only if Kugelblitz has no client of its own.
    @Test func theFrontProcessItselfBeatsOneSteeringIt() {
        let glider = claimant(1, apps: ["me.metaebene.Kugelblitz", "com.apple.Maps"])
        let kugelblitz = claimant(2, pid: 500, apps: ["me.metaebene.Kugelblitz"])
        #expect(Arbiter.decide([glider, kugelblitz], frontmostApp: "me.metaebene.Kugelblitz", frontmostProcess: 500).holder == 2)
        #expect(Arbiter.decide([glider, kugelblitz], frontmostApp: "com.apple.Maps", frontmostProcess: 600).holder == 1)
    }

    /// ADR-0014: an app has a client of its own when the client runs in the app's process and claims it; one steering
    /// apps from outside (Space Glider) or a process without a bundle (a CLI client) makes none.
    @Test func appsWithOwnClientAreTheProcessesThatClaimThemselves() {
        let names: [Int32: String] = [500: "me.metaebene.Kugelblitz", 600: "com.cockos.reaper", 700: "me.metaebene.SpaceGlider",
                                      800: "me.metaebene.Stagehand"]
        let glider = claimant(1, pid: 700, apps: ["me.metaebene.Kugelblitz", "com.apple.Maps"])
        let kugelblitz = claimant(2, pid: 500, apps: ["me.metaebene.Kugelblitz"])
        let shuttle = claimant(3, pid: 600, apps: ["com.cockos.reaper"])
        let stagehand = claimant(4, pid: 800, apps: [], background: true)
        let cli = claimant(5, pid: 900, apps: ["com.apple.Maps"])
        let secondKugelblitz = claimant(6, pid: 500, apps: ["me.metaebene.Kugelblitz"])
        #expect(Arbiter.appsWithOwnClient([glider, kugelblitz, shuttle, stagehand, cli, secondKugelblitz],
                                          bundleID: { names[$0] }) == ["com.cockos.reaper", "me.metaebene.Kugelblitz"])
        #expect(Arbiter.appsWithOwnClient([glider, stagehand, cli], bundleID: { names[$0] }).isEmpty)
    }

    /// In the background, whoever last had it in front wins; a client that never had it in front comes last.
    @Test func backgroundGoesToTheLatestFrontUse() {
        let stagehand = claimant(1, background: true)
        let kugelblitz = claimant(2, apps: ["me.metaebene.Kugelblitz"], background: true, lastFrontUse: 3)
        let other = claimant(3, apps: ["x"], background: true, lastFrontUse: 7)
        #expect(Arbiter.decide([stagehand, kugelblitz], frontmostApp: "com.apple.finder", frontmostProcess: 1).holder == 2)
        #expect(Arbiter.decide([stagehand, kugelblitz, other], frontmostApp: "com.apple.finder", frontmostProcess: 1).holder == 3)
        // Stagehand claims its own app too and so may have had it in front last: still last in the background.
        let stagehandFront = Claimant(id: 5, processID: 105, claim: Claim(apps: ["me.metaebene.stagehand"], background: true,
                                                                         backgroundLast: true), connected: 5, lastFrontUse: 99)
        #expect(Arbiter.decide([stagehandFront, kugelblitz], frontmostApp: "com.apple.finder", frontmostProcess: 1).holder == 2)
        #expect(Arbiter.decide([stagehandFront, kugelblitz], frontmostApp: "me.metaebene.stagehand", frontmostProcess: 105).holder == 5)
        // Two that never had it in front: the earlier connection.
        let late = claimant(4, background: true)
        #expect(Arbiter.decide([late, stagehand], frontmostApp: nil, frontmostProcess: nil).holder == 1)
    }
}

struct WireTests {
    @Test func messagesSurviveLines() {
        var decoder = LineDecoder<ClientMessage>()
        let hello = ClientMessage.hello(Hello(version: 1, processID: 42, name: "Kugelblitz",
                                              claim: Claim(apps: ["me.metaebene.Kugelblitz"], background: true)))
        let data = LineEncoder.encode(hello) + LineEncoder.encode(ClientMessage.takeOver(version: 2))
        // Split in the middle of the first line: nothing until the newline arrives.
        #expect(decoder.feed(data.prefix(10)).isEmpty)
        #expect(decoder.feed(data.dropFirst(10)) == [hello, .takeOver(version: 2)])
    }

    @Test func newestBrokerIsNotReplacedByAnOlderOne() throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let place = BrokerPlace(directory: directory)
        place.recordNewest(.init(version: 2, path: "/bin/sh"))
        place.recordNewest(.init(version: 1, path: "/bin/ls"))
        #expect(place.readNewest() == .init(version: 2, path: "/bin/sh"))
        // A newer one recorded whose program is gone does not count.
        place.recordNewest(.init(version: 5, path: "/nonexistent"))
        place.recordNewest(.init(version: 3, path: "/bin/ls"))
        #expect(place.readNewest() == .init(version: 3, path: "/bin/ls"))
    }
}

struct IdentityTests {
    /// Serial number first, then the Bluetooth address, then model and USB port (ADR-0003).
    @Test func identityOrder() {
        func device(serial: String? = nil, transport: String, address: String? = nil, vendor: Int, product: Int,
                    location: Int) -> SpaceMouseDevice {
            SpaceMouseDevice(id: "", vendorID: vendor, productID: product, name: "?", transport: transport,
                             serialNumber: serial, bluetoothAddress: address, locationID: location)
        }
        #expect(Devices.identity(of: device(serial: "Z5024520019", transport: "Bluetooth", address: "AC-FA-E4-00-11-22",
                                            vendor: 0x256F, product: 0xC63A, location: 1)) == "serial:Z5024520019")
        #expect(Devices.identity(of: device(transport: "Bluetooth", address: "AC-FA-E4-00-11-22", vendor: 0x256F,
                                            product: 0xC63A, location: 1)) == "bt:ac:fa:e4:00:11:22")
        #expect(Devices.identity(of: device(transport: "USB", vendor: 0x046D, product: 0xC626, location: 0x0211_0000))
            == "port:046d:c626@02110000")
        #expect(Devices.identity(of: device(transport: "Bluetooth Low Energy", address: "AC-FA-E4-00-11-22", vendor: 0x256F,
                                            product: 0xC63A, location: 1)) == "bt:ac:fa:e4:00:11:22")
        // A Bluetooth device without an address falls back to the port form.
        #expect(Devices.identity(of: device(transport: "Bluetooth", address: "", vendor: 0x256F, product: 0xC63A, location: 7))
            == "port:256f:c63a@00000007")
    }
}

struct TransportTests {
    /// macOS calls the SpaceMouse Wireless's transport "Bluetooth Low Energy" (seen on 27.3.1); its LED lights only on
    /// the cable.
    @Test(arguments: [("Bluetooth", true), ("Bluetooth Low Energy", true), ("bluetooth low energy", true),
                      ("USB", false), ("usb", false)])
    func bluetoothIsToldFromTheCable(transport: String, bluetooth: Bool) {
        let wireless = SpaceMouseDevice(id: "serial:Z1", vendorID: 0x256F, productID: 0xC63A, name: "SpaceMouse Wireless",
                                        transport: transport, hasLED: true)
        #expect(wireless.isBluetooth == bluetooth)
        #expect(wireless.isUSB == !bluetooth)
        #expect(wireless.canLightLED == !bluetooth)
    }
}

struct MessageTests {
    @Test func axesAndButtonsSurviveTheWire() {
        var decoder = LineDecoder<BrokerMessage>()
        let messages: [BrokerMessage] = [
            .axes(device: "port:1", axes: SpaceMouseAxes(x: 350, y: -2, z: 151, rx: 0, ry: 1, rz: -350)),
            .buttons(device: "port:1", held: [.menu, .fit]),
            .devices([SpaceMouseDevice(id: "serial:Z1", vendorID: 0x256F, productID: 0xC63A, name: "SpaceMouse Wireless",
                                       transport: "Bluetooth", serialNumber: "Z1", battery: 80, charging: false)]),
        ]
        #expect(decoder.feed(messages.map { LineEncoder.encode($0) }.reduce(Data(), +)) == messages)
    }
}

struct ProbeMessageTests {
    /// Protocol 2 (ADR-0005, ADR-0006): raw reports, descriptions, buttons beyond 32 bits.
    @Test func probeMessagesSurviveTheWire() {
        var decoder = LineDecoder<BrokerMessage>()
        let messages: [BrokerMessage] = [
            .report(device: "port:1", bytes: [0x03, 0x01, 0x00]),
            .buttons(device: "port:1", held: [.space, .tab, .key1]),
            .description(DeviceDescription(device: "port:1", properties: ["Product": "SpaceMouse Compact"],
                                           reportDescriptor: [0x05, 0x01], featureReports: [.init(id: 8, bytes: [8, 0x53]),
                                                                                            .init(id: 5, error: "GET failed")],
                                           featureReportsVia: "HID device")),
        ]
        #expect(decoder.feed(messages.map { LineEncoder.encode($0) }.reduce(Data(), +)) == messages)
        var clientDecoder = LineDecoder<ClientMessage>()
        let asked: [ClientMessage] = [.describe(device: "port:1"), .claim(Claim(apps: ["me.metaebene.SpaceProbe"], raw: true))]
        #expect(clientDecoder.feed(asked.map { LineEncoder.encode($0) }.reduce(Data(), +)) == asked)
    }

    /// A device from a broker of protocol 1 lacks the new fields; one of protocol 2 brings them.
    @Test func devicesOfBothProtocols() throws {
        let old = #"{"id":"port:1","vendorID":9583,"productID":50741,"name":"SpaceMouse Compact","transport":"USB","enabled":true,"state":"open"}"#
        let device = try JSONDecoder().decode(SpaceMouseDevice.self, from: Data(old.utf8))
        #expect(device.buttons == nil && device.knowledge == nil)
        #expect(device.twoButtons.left == .left)
        #expect(device.canLightLED)
        let guessed = SpaceMouseDevice(id: "port:2", vendorID: 0x256F, productID: 0xC6FF, name: "Future", transport: "USB",
                                       knowledge: .guessed, buttons: [.menu, .fit, .key1], hasLED: false)
        #expect(guessed.twoButtons.left == .menu)
        let traveler = SpaceMouseDevice(id: "port:3", vendorID: 0x046D, productID: 0xC623, name: "SpaceTraveler USB",
                                        transport: "USB", buttons: SpaceMouseModel.spaceTraveler.buttons, hasLED: true)
        #expect(traveler.twoButtons.left == .key1 && traveler.twoButtons.right == .key2)
        #expect(!guessed.canLightLED)
        let wireless = SpaceMouseDevice(id: "bt:1", vendorID: 0x256F, productID: 0xC63A, name: "SpaceMouse Wireless",
                                        transport: "Bluetooth", hasLED: true)
        #expect(!wireless.canLightLED)
    }

    @Test func receiverSlotsHaveIdentitiesOfTheirOwn() {
        let slot = SpaceMouseDevice(id: "", vendorID: 0x256F, productID: 0xC652, name: "?", transport: "USB", locationID: 0x0211_0000)
        #expect(Devices.identity(of: slot, slot: 2) == "port:256f:c652@02110000/2")
    }
}
