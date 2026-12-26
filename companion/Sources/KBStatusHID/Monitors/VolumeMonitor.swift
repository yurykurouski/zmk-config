import CoreAudio
import Foundation

public struct VolumeState: Equatable {
    public var volume: Int          // 0...100
    public var muted: Bool
    public var available: Bool      // false for outputs with no volume control (some HDMI/aggregate devices)

    public init(volume: Int, muted: Bool, available: Bool) {
        self.volume = volume
        self.muted = muted
        self.available = available
    }
}

/// Reports the default output device's volume and mute state, following device switches.
/// Callbacks arrive on the main queue.
public final class VolumeMonitor {
    public var onChange: ((VolumeState) -> Void)?

    private struct Listener {
        let object: AudioObjectID
        var address: AudioObjectPropertyAddress
        let block: AudioObjectPropertyListenerBlock
    }

    private var listeners: [Listener] = []
    private var currentDevice: AudioObjectID?
    private var last: VolumeState?

    public init() {}

    public func start() {
        var defaultDevice = Self.address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal, element: kAudioObjectPropertyElementMain)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.attachToDefaultDevice() }
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultDevice, .main, block)
        attachToDefaultDevice()
    }

    // MARK: - Device attachment

    private func attachToDefaultDevice() {
        for listener in listeners {
            var address = listener.address
            AudioObjectRemovePropertyListenerBlock(listener.object, &address, .main, listener.block)
        }
        listeners = []
        currentDevice = Self.defaultOutputDevice()

        guard let device = currentDevice else {
            publish(VolumeState(volume: 0, muted: false, available: false))
            return
        }

        // Removal above is not guaranteed to take effect (Swift may bridge the closure to a new block, which
        // CoreAudio does not recognise), so ignore calls from a device that is no longer the output.
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, self.currentDevice == device else { return }
            self.publishCurrent(device)
        }
        for element in [kAudioObjectPropertyElementMain, 1, 2] {
            for selector in [kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyMute] {
                var address = Self.address(selector, scope: kAudioDevicePropertyScopeOutput, element: element)
                if AudioObjectHasProperty(device, &address),
                   AudioObjectAddPropertyListenerBlock(device, &address, .main, block) == noErr {
                    listeners.append(Listener(object: device, address: address, block: block))
                }
            }
        }
        publishCurrent(device)
    }

    private func publishCurrent(_ device: AudioObjectID) {
        publish(Self.state(of: device))
    }

    private func publish(_ state: VolumeState) {
        guard state != last else { return }
        last = state
        onChange?(state)
    }

    // MARK: - CoreAudio reads

    private static func address(_ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope,
                                element: AudioObjectPropertyElement) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    private static func defaultOutputDevice() -> AudioObjectID? {
        var address = address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal, element: kAudioObjectPropertyElementMain)
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == noErr && device != kAudioObjectUnknown ? device : nil
    }

    private static func float(_ device: AudioObjectID, _ selector: AudioObjectPropertySelector, element: AudioObjectPropertyElement) -> Float32? {
        var address = address(selector, scope: kAudioDevicePropertyScopeOutput, element: element)
        guard AudioObjectHasProperty(device, &address) else { return nil }
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func flag(_ device: AudioObjectID, element: AudioObjectPropertyElement) -> Bool? {
        var address = address(kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeOutput, element: element)
        guard AudioObjectHasProperty(device, &address) else { return nil }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value != 0 : nil
    }

    private static func state(of device: AudioObjectID) -> VolumeState {
        let scalar: Float32?
        if let master = float(device, kAudioDevicePropertyVolumeScalar, element: kAudioObjectPropertyElementMain) {
            scalar = master
        } else {
            let channels = [1, 2].compactMap { float(device, kAudioDevicePropertyVolumeScalar, element: AudioObjectPropertyElement($0)) }
            scalar = channels.isEmpty ? nil : channels.reduce(0, +) / Float32(channels.count)
        }
        let muted = flag(device, element: kAudioObjectPropertyElementMain) ?? flag(device, element: 1) ?? false
        guard let scalar else { return VolumeState(volume: 0, muted: muted, available: false) }
        return VolumeState(volume: Int((scalar * 100).rounded()), muted: muted, available: true)
    }
}
