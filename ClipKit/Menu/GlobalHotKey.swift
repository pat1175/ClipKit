import Carbon.HIToolbox

/// System-wide shortcut through Carbon's RegisterEventHotKey, which needs no Accessibility permission.
@MainActor
final class GlobalHotKey {
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
    }

    func register(_ choice: HotKeyChoice?) {
        unregister()
        guard let choice else { return }

        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            let status = InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
                guard let userData else { return OSStatus(eventNotHandledErr) }
                // Carbon delivers hot key events on the main thread.
                MainActor.assumeIsolated {
                    Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue().action()
                }
                return noErr
            }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
            guard status == noErr else {
                NSLog("ClipKit: InstallEventHandler failed (\(status))")
                return
            }
        }

        let id = EventHotKeyID(signature: OSType(0x434C_4B54) /* 'CLKT' */, id: 1)
        let status = RegisterEventHotKey(choice.keyCode, choice.carbonModifiers, id, GetApplicationEventTarget(), 0, &hotKey)
        if status != noErr {
            NSLog("ClipKit: RegisterEventHotKey failed (\(status)); the shortcut may be taken by another app")
        }
    }

    private func unregister() {
        if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
    }
}
