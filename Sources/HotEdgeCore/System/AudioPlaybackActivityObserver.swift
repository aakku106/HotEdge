import AppKit
import CoreAudio
import Foundation

/// Event-driven observer for apps producing audio output. It uses CoreAudio's
/// process objects, so idle observation costs no timers, process launches or
/// Apple Events. `MusicBehaviorController` uses it to avoid polling YouTube
/// when there is no background music to pause.
///
/// All methods and callbacks are expected on the main thread.
final class AudioPlaybackActivityObserver: MusicPlaybackActivityObserving {
    static let shared = AudioPlaybackActivityObserver()

    private struct Listener {
        let object: AudioObjectID
        let address: AudioObjectPropertyAddress
        let block: AudioObjectPropertyListenerBlock
    }

    var onChange: (() -> Void)?
    let isSupported: Bool
    private(set) var activeBundleIdentifiers: Set<String> = []

    private var observing = false
    private var systemListener: Listener?
    private var processListeners: [AudioObjectID: Listener] = [:]
    private var observedProcessIDs: Set<AudioObjectID> = []
    private var runningOutputProcessIDs: Set<AudioObjectID> = []
    private var bundleIdentifiers: [AudioObjectID: String] = [:]

    private init() {
        var address = Self.address(kAudioHardwarePropertyProcessObjectList)
        isSupported = AudioObjectHasProperty(AudioObjectID(kAudioObjectSystemObject), &address)
    }

    func startObserving() {
        guard !observing else { return }
        observing = true
        guard isSupported else { return }

        var address = Self.address(kAudioHardwarePropertyProcessObjectList)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.refreshProcesses(notify: true)
        }
        let status = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            DispatchQueue.main,
            block
        )
        if status == noErr {
            systemListener = Listener(
                object: AudioObjectID(kAudioObjectSystemObject),
                address: address,
                block: block
            )
        }
        refreshProcesses(notify: false)
    }

    func stopObserving() {
        guard observing else { return }
        observing = false
        if let systemListener {
            remove(systemListener)
        }
        systemListener = nil
        processListeners.values.forEach(remove)
        processListeners.removeAll()
        observedProcessIDs.removeAll()
        runningOutputProcessIDs.removeAll()
        bundleIdentifiers.removeAll()
        activeBundleIdentifiers.removeAll()
    }

    // MARK: - Process observation

    private func refreshProcesses(notify: Bool) {
        guard observing else { return }
        let objects = readProcessObjectList()
        let current = Set(objects)

        for id in Array(processListeners.keys) where !current.contains(id) {
            if let listener = processListeners.removeValue(forKey: id) {
                remove(listener)
            }
        }
        for id in Array(bundleIdentifiers.keys) where !current.contains(id) {
            bundleIdentifiers.removeValue(forKey: id)
        }
        observedProcessIDs = current

        for id in objects {
            bundleIdentifiers[id] = bundleIdentifier(for: id)

            guard processListeners[id] == nil else { continue }
            // CoreAudio does not deliver notifications for
            // kAudioProcessPropertyIsRunningOutput, but it does for the
            // process-wide kAudioProcessPropertyIsRunning. Re-read the output
            // property when either input or output IO changes.
            var address = Self.address(kAudioProcessPropertyIsRunning)
            guard AudioObjectHasProperty(id, &address) else { continue }

            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                self?.refreshRunningOutput(notify: true)
            }
            let status = AudioObjectAddPropertyListenerBlock(
                id,
                &address,
                DispatchQueue.main,
                block
            )
            if status == noErr {
                processListeners[id] = Listener(
                    object: id,
                    address: address,
                    block: block
                )
            }
        }

        refreshRunningOutput(notify: notify)
    }

    private func refreshRunningOutput(notify: Bool) {
        guard observing else { return }
        let running = Set(observedProcessIDs.filter(isOutputRunning))
        let active = Set(
            running.compactMap { bundleIdentifiers[$0] }.filter { !$0.isEmpty }
        )
        let changed = running != runningOutputProcessIDs
            || active != activeBundleIdentifiers
        runningOutputProcessIDs = running
        activeBundleIdentifiers = active
        if notify, changed {
            onChange?()
        }
    }

    private func readProcessObjectList() -> [AudioObjectID] {
        var address = Self.address(kAudioHardwarePropertyProcessObjectList)
        var dataSize: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return []
        }

        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        var objects = [AudioObjectID](repeating: 0, count: count)
        let status = AudioObjectGetPropertyData(system, &address, 0, nil, &dataSize, &objects)
        guard status == noErr else { return [] }
        let actualCount = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        return Array(objects.prefix(actualCount))
    }

    private func bundleIdentifier(for object: AudioObjectID) -> String {
        var address = Self.address(kAudioProcessPropertyBundleID)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value)
        if status == noErr, let value {
            let bundle = value.takeRetainedValue() as String
            if !bundle.isEmpty {
                return bundle
            }
        }

        // Some helper processes do not expose a bundle identifier through
        // CoreAudio, but their PID still maps to a running application.
        var pidAddress = Self.address(kAudioProcessPropertyPID)
        var pidValue: UInt32 = 0
        var pidSize = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(
            object,
            &pidAddress,
            0,
            nil,
            &pidSize,
            &pidValue
        ) == noErr else {
            return ""
        }
        let pid = pid_t(bitPattern: pidValue)
        return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ""
    }

    private func isOutputRunning(_ object: AudioObjectID) -> Bool {
        var address = Self.address(kAudioProcessPropertyIsRunningOutput)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value)
        return status == noErr && value != 0
    }

    private func remove(_ listener: Listener) {
        var address = listener.address
        AudioObjectRemovePropertyListenerBlock(
            listener.object,
            &address,
            DispatchQueue.main,
            listener.block
        )
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
    }
}
