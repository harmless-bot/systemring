import AppKit
import CoreAudio
import Synchronization

enum SoundDevice {
    static let system = AudioObjectID(kAudioObjectSystemObject)
    static let global = kAudioObjectPropertyScopeGlobal
    static let input = kAudioDevicePropertyScopeInput
    static let output = kAudioDevicePropertyScopeOutput
    static func address(_ key: UInt32,_ scope: UInt32 = global,_ element: UInt32 = 0) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: key,mScope: scope,mElement: element)
    }
    static func read<T>(_ obj: AudioObjectID,_ addr: AudioObjectPropertyAddress,_ initial: T) -> T? {
        var a = addr, v = initial, size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutablePointer(to: &v) { AudioObjectGetPropertyData(obj,&a,0,nil,&size,$0) }
        return status == noErr ? v : nil
    }
    static func string(_ obj: AudioObjectID,_ key: UInt32) -> String? {
        var a = address(key), value: Unmanaged<CFString>?, n = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(obj,&a,0,nil,&n,&value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }
    static func ids(_ obj: AudioObjectID,_ addr: AudioObjectPropertyAddress) -> [AudioObjectID] {
        var a = addr, n: UInt32 = 0
        let stride = MemoryLayout<AudioObjectID>.stride
        guard AudioObjectGetPropertyDataSize(obj, &a, 0, nil, &n) == noErr,
              Int(n) >= stride, Int(n).isMultiple(of: stride) else { return [] }
        let capacity = Int(n) / stride
        var result = [AudioObjectID](repeating: 0, count: capacity)
        let status = result.withUnsafeMutableBytes { buffer -> OSStatus in
            guard let base = buffer.baseAddress else { return kAudioHardwareBadPropertySizeError }
            return AudioObjectGetPropertyData(obj, &a, 0, nil, &n, base)
        }
        let written = Int(n) / stride
        guard status == noErr, written <= capacity else { return [] }
        return Array(result.prefix(written))
    }
    static func write<T>(_ obj: AudioObjectID,_ addr: AudioObjectPropertyAddress,_ value: T) -> Bool {
        var a = addr, v = value, writable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(obj,&a,&writable) == noErr, writable.boolValue else { return false }
        return withUnsafePointer(to: &v) { AudioObjectSetPropertyData(obj,&a,0,nil,UInt32(MemoryLayout<T>.size),$0) == noErr }
    }
    static func current(_ mic: Bool) -> AudioObjectID {
        read(system,address(mic ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice),UInt32(0)) ?? 0
    }
    static func level(_ mic: Bool,_ setting: Int? = nil) throws -> Int {
        let obj = current(mic), scope = mic ? input : output
        var values = [Float]()
        for ch: UInt32 in [0,1,2] {
            let a = address(kAudioDevicePropertyVolumeScalar,scope,ch)
            guard let original = read(obj,a,Float(0)) else { continue }
            if let setting {
                let v = Float(setting)/100
                guard write(obj,a,v) else { continue }
                if setting > 0 { _ = write(obj,address(kAudioDevicePropertyMute, scope, ch),UInt32(0)) }
                values.append(v)
            } else { values.append(original) }
            if ch == 0 { break }
        }
        guard !values.isEmpty else { throw DialError(mic ? "This microphone has no adjustable gain." : "This output uses its own volume control.") }
        return Int((100 * values.reduce(0,+) / Float(values.count)).rounded())
    }
    static var remembered: [AudioObjectID:Int] = [:]
    static func mute(_ mic: Bool, force: Bool = false) throws {
        let obj = current(mic), scope = mic ? input : output
        let a = address(kAudioDevicePropertyMute,scope)
        if let muted = read(obj,a,UInt32(0)), write(obj,a,UInt32(force || muted == 0 ? 1 : 0)) { return }
        let level = try level(mic)
        if level > 0 { remembered[obj] = level }
        _ = try self.level(mic,force || level > 0 ? 0 : remembered[obj] ?? 50)
    }
    static func outputs() -> [(AudioObjectID,String)] {
        ids(system,address(kAudioHardwarePropertyDevices)).compactMap { id in
            guard read(id,address(kAudioDevicePropertyDeviceIsAlive),UInt32(0)) == 1,
                  !ids(id,address(kAudioDevicePropertyStreams,output)).isEmpty,
                  let name = string(id,kAudioObjectPropertyName), !name.hasPrefix("SystemRing ·"),
                  read(id,address(kAudioDevicePropertyIsHidden),UInt32(0)) != 1 else { return nil }
            return (id,name)
        }
    }
    static func select(_ id: AudioObjectID) throws {
        guard write(system,address(kAudioHardwarePropertyDefaultOutputDevice),id) else { throw DialError("Couldn’t switch the sound output.") }
    }
    static func playingApps() -> [(AudioObjectID,String,String)] {
        let applications = Dictionary(uniqueKeysWithValues: NSWorkspace.shared.runningApplications.map { ($0.processIdentifier, $0) })
        return ids(system,address(kAudioHardwarePropertyProcessObjectList)).compactMap { id in
            guard read(id,address(kAudioProcessPropertyIsRunningOutput),UInt32(0)) == 1,
                  let pid = read(id,address(kAudioProcessPropertyPID),Int32(0)),
                  let app = applications[pid], let bundle = app.bundleIdentifier,
                  bundle != Bundle.main.bundleIdentifier else { return nil }
            return (id, bundle, app.localizedName ?? bundle)
        }
    }
}

// Keep the callback's state separate from the route, so releasing a route can never
// make the active audio callback stop itself.
private final class TapGain: Sendable {
    let requested = Atomic<UInt32>(Float(1).bitPattern)
}

final class AppAudioRoute {
    let output: AudioObjectID
    private var tap: AudioObjectID = 0, aggregate: AudioObjectID = 0
    private var io: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "SystemRing.audio.output",qos: .userInteractive)
    private let gain = TapGain()
    private(set) var level = 100
    init(processes: [AudioObjectID]) throws {
        output = SoundDevice.current(false)
        guard let uid = SoundDevice.string(output,kAudioDevicePropertyDeviceUID), !processes.isEmpty else { throw DialError("No active audio stream.") }
        let description = CATapDescription(stereoMixdownOfProcesses: processes)
        description.name = "SystemRing · App volume"
        description.isPrivate = true
        description.muteBehavior = .mutedWhenTapped
        func check(_ status: OSStatus) throws { if status != noErr { throw DialError("App audio is unavailable (\(status)). Check System Audio Recording access.") } }
        do {
            try check(AudioHardwareCreateProcessTap(description,&tap))
            let config: [String:Any] = [kAudioAggregateDeviceUIDKey: UUID().uuidString,kAudioAggregateDeviceNameKey:"SystemRing · App output",
                kAudioAggregateDeviceIsPrivateKey:true,kAudioAggregateDeviceMainSubDeviceKey:uid,
                kAudioAggregateDeviceSubDeviceListKey:[[kAudioSubDeviceUIDKey:uid]],
                kAudioAggregateDeviceTapListKey:[[kAudioSubTapUIDKey:description.uuid.uuidString,kAudioSubTapDriftCompensationKey:true]],
                kAudioAggregateDeviceTapAutoStartKey:true]
            try check(AudioHardwareCreateAggregateDevice(config as CFDictionary,&aggregate))
            guard let format = SoundDevice.read(tap, SoundDevice.address(kAudioTapPropertyFormat), AudioStreamBasicDescription()), format.mFormatID == kAudioFormatLinearPCM,
                  format.mBitsPerChannel == 32, format.mFormatFlags & kAudioFormatFlagIsFloat != 0 else { throw DialError("This stream uses an unsupported audio format.") }
            try check(AudioDeviceCreateIOProcIDWithBlock(&io,aggregate,queue) { [gain] _,input,_,output,_ in
                let volume = Float(bitPattern: gain.requested.load(ordering: .relaxed))
                let source = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
                let dest = UnsafeMutableAudioBufferListPointer(output)
                guard let s = source.last, let raw = s.mData, s.mNumberChannels == 2 else { return }
                let samples = raw.assumingMemoryBound(to: Float.self), frames = Int(s.mDataByteSize)/8
                var firstChannel = 0
                for buffer in dest {
                    guard let data = buffer.mData else { continue }
                    let out = data.assumingMemoryBound(to: Float.self), channels = Int(buffer.mNumberChannels)
                    guard channels > 0 else { continue }
                    let count = Int(buffer.mDataByteSize)/4
                    for i in 0..<count {
                        let channel = firstChannel + i % channels, frame = i/channels
                        out[i] = frame < frames && channel < 2 ? samples[frame*2+channel] * volume : 0
                    }
                    firstChannel += channels
                }
            })
            try check(AudioDeviceStart(aggregate,io))
        } catch { stop(); throw error }
    }
    func set(_ newValue: Int) {
        level = newValue
        gain.requested.store((Float(newValue) / 100).bitPattern, ordering: .relaxed)
    }
    func stop() {
        if let io { AudioDeviceStop(aggregate,io); AudioDeviceDestroyIOProcID(aggregate,io); self.io = nil }
        if aggregate != 0 { AudioHardwareDestroyAggregateDevice(aggregate); aggregate = 0 }
        if tap != 0 { AudioHardwareDestroyProcessTap(tap); tap = 0 }
    }
    deinit { stop() }
}
