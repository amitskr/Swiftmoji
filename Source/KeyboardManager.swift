import Cocoa
import ApplicationServices
import SwiftUI

// Global event tap callback
func eventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let manager = KeyboardManager.shared else {
        return Unmanaged.passUnretained(event)
    }
    
    if manager.isAutoCompleting {
        return Unmanaged.passUnretained(event)
    }
    
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        // Re-enable the tap if macOS disables it
        if let tap = manager.eventTap {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
        return Unmanaged.passUnretained(event)
    }
    
    if type == .keyDown {
        if let nsEvent = NSEvent(cgEvent: event) {
            let processed = manager.handleKeyEvent(nsEvent, event: event)
            if processed {
                return nil // Swallow the key
            }
        }
    }
    
    return Unmanaged.passUnretained(event)
}

class KeyboardManager {
    static var shared: KeyboardManager?
    
    fileprivate var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    
    let floatingPanel: FloatingPanel
    
    // Autocomplete tracking state
    var isTracking = false
    var currentQuery = ""
    var selectedIndex = 0
    var matches: [EmojiItem] = []
    var gifMatches: [GifItem] = []
    private var gifSearchWorkItem: DispatchWorkItem?
    
    // Safety guard to avoid recursive loops when inserting emojis
    var isAutoCompleting = false
    
    // Screen coordinates for caret
    var caretPosition: CGPoint = .zero
    
    var triggerCharacter: String {
        let char = UserDefaults.standard.string(forKey: "triggerCharacter") ?? "\\"
        return char.isEmpty ? "\\" : char
    }
    
    var triggerLength: Int {
        return UserDefaults.standard.bool(forKey: "useDoubleTrigger") ? 2 : 1
    }
    
    // Double key consecutive tracking
    var lastTypedChar = ""
    var lastTypedTime = Date()
    
    init(floatingPanel: FloatingPanel) {
        self.floatingPanel = floatingPanel
        KeyboardManager.shared = self
    }
    
    func start() {
        let eventMask = (1 << CGEventType.keyDown.rawValue)
        
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(eventMask),
            callback: eventTapCallback,
            userInfo: nil
        ) else {
            print("Failed to create event tap")
            return
        }
        
        self.eventTap = tap
        self.runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        print("KeyboardManager active and hook registered.")
    }
    
    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
    }
    
    // Main key event processing
    func handleKeyEvent(_ nsEvent: NSEvent, event: CGEvent) -> Bool {
        let keyCode = nsEvent.keyCode
        
        // Intercept Control-Command-Space (macOS default emoji picker shortcut)
        // to open our custom premium Emoji Browser instead!
        let flags = nsEvent.modifierFlags
        if keyCode == 49 && flags.contains(.command) && flags.contains(.control) {
            DispatchQueue.main.async {
                AppDelegate.shared?.openEmojiBrowser()
            }
            return true // Swallow the event so the native picker doesn't open
        }
        
        let chars = nsEvent.characters ?? ""
        
        // Ignore modifier-only key events (which have empty characters) to prevent resetting states
        if chars.isEmpty {
            return false
        }
        
        let isEscape = keyCode == 53
        let isEnter = keyCode == 36 || keyCode == 76
        let isTab = keyCode == 48
        let isBackspace = keyCode == 51
        let isArrowDown = keyCode == 125
        let isArrowUp = keyCode == 126
        
        if !isTracking {
            // Trigger character starts autocomplete tracking
            if chars == triggerCharacter {
                let useDoubleTrigger = UserDefaults.standard.bool(forKey: "useDoubleTrigger")
                if useDoubleTrigger {
                    let now = Date()
                    let timeDiff = now.timeIntervalSince(lastTypedTime)
                    if lastTypedChar == triggerCharacter && timeDiff < 0.8 {
                        // Double trigger activated!
                        isTracking = true
                        currentQuery = ""
                        selectedIndex = 0
                        matches = []
                        gifMatches = []
                        lastTypedChar = "" // Reset

                        filterEmojis()
                        detectCaretPositionAsync()
                    } else {
                        // First trigger key typed. Save state.
                        lastTypedChar = triggerCharacter
                        lastTypedTime = now
                    }
                } else {
                    // Single trigger activated!
                    isTracking = true
                    currentQuery = ""
                    selectedIndex = 0
                    matches = []
                    gifMatches = []

                    filterEmojis()
                    detectCaretPositionAsync()
                }
                return false // Let trigger character propagate to doc
            } else {
                // Typed anything else, reset consecutive sequence
                lastTypedChar = ""
            }
            return false
        } else {
            // Active tracking session
            
            // If the user types the closing trigger after a query and we have a valid selection, complete it!
            if chars == triggerCharacter && !currentQuery.isEmpty && (!matches.isEmpty || !gifMatches.isEmpty) {
                insertSelectedEmoji()
                return true // Swallow the trigger and insert
            }
            
            if isEscape {
                cancelTracking()
                return true // Swallow escape to close the panel cleanly
            }
            
            let totalItems = matches.count + gifMatches.count + 1
            
            if isArrowDown {
                selectedIndex = (selectedIndex + 1) % totalItems
                updateUI()
                return true // Swallow arrow
            }
            
            if isArrowUp {
                selectedIndex = (selectedIndex - 1 + totalItems) % totalItems
                updateUI()
                return true // Swallow arrow
            }
            
            if isEnter || isTab {
                insertSelectedEmoji()
                return true // Swallow enter/tab and auto-complete
            }
            
            if isBackspace {
                if currentQuery.isEmpty {
                    cancelTracking()
                    return false // Let backspace delete the leading trigger
                } else {
                    currentQuery.removeLast()
                    filterEmojis()
                    return false // Let backspace delete character normally
                }
            }
            
            // Only allow standard shortcode characters (alphanumeric, underscore, plus, minus)
            if let firstChar = chars.first {
                let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_+-"))
                if firstChar.unicodeScalars.allSatisfy({ allowed.contains($0) }) {
                    currentQuery.append(firstChar)
                    filterEmojis()
                    return false // Let character propagate to text editor
                } else {
                    // Any other character (space, slash, punctuation) breaks the tracking
                    cancelTracking()
                    return false // Let the character pass through
                }
            }
            
            return false
        }
    }
    
    func insertSelectedEmoji() {
        let shortcutLength = currentQuery.count + triggerLength // Query characters + trigger length (1 or 2)
        
        isAutoCompleting = true
        
        // Hide panel immediately for instantaneous UI feel
        floatingPanel.hidePanel()
        isTracking = false
        
        // Delete the shortcut by posting backspaces
        sendBackspace(count: shortcutLength)
        
        let browseIndex = matches.count + gifMatches.count
        
        if selectedIndex == browseIndex {
            // Option "Browse all emoji & GIFs..." is selected.
            DispatchQueue.main.async {
                AppDelegate.shared?.openEmojiBrowser()
            }
        } else if selectedIndex >= 0 && selectedIndex < matches.count {
            // Standard emoji selection
            let baseEmoji = matches[selectedIndex].emoji
            var finalEmoji = baseEmoji
            
            // Increment usage statistics in UserDefaults
            let usageKey = "emojiUsageCount"
            var usage = UserDefaults.standard.dictionary(forKey: usageKey) as? [String: Int] ?? [:]
            let currentCount = usage[baseEmoji] ?? 0
            usage[baseEmoji] = currentCount + 1
            UserDefaults.standard.set(usage, forKey: usageKey)
            
            // Apply skin tone modifier if applicable
            let tone = UserDefaults.standard.integer(forKey: "skinTone")
            let skinToneModifiers = ["", "🏻", "🏼", "🏽", "🏾", "🏿"]
            let skinToneSupportedBaseEmojis: Set<String> = [
                "👍", "👎", "👋", "🤚", "🖐️", "✋", "🖖", "👌", "🤌", "🤏",
                "✌️", "🤞", "🤟", "🤘", "🤙", "👈", "👉", "👆", "🖕", "👇",
                "☝️", "✊", "👊", "🤛", "🤜", "👏", "🙌", "👐", "🤲", "🤝",
                "🙏", "✍️", "💅", "🤳", "💪", "👂", "👃"
            ]
            
            if tone > 0 && tone < skinToneModifiers.count {
                if skinToneSupportedBaseEmojis.contains(baseEmoji) {
                    finalEmoji = baseEmoji + skinToneModifiers[tone]
                }
            }
            
            typeString(finalEmoji)
            
            // Play pop sound if enabled
            if UserDefaults.standard.bool(forKey: "soundEffects") {
                NSSound(named: "Pop")?.play()
            }
        } else if selectedIndex >= matches.count && selectedIndex < browseIndex {
            // GIF suggestion selection from HUD!
            let gifIndex = selectedIndex - matches.count
            let selectedGif = gifMatches[gifIndex]
            
            GifService.shared.copyGifToClipboard(item: selectedGif) { success in
                if success {
                    GifService.shared.simulatePaste()
                }
            }
        }
        
        isAutoCompleting = false
    }
    
    func cancelTracking() {
        isTracking = false
        gifSearchWorkItem?.cancel()
        gifSearchWorkItem = nil
        floatingPanel.hidePanel()
    }
    
    func filterEmojis() {
        gifSearchWorkItem?.cancel()
        
        if currentQuery.isEmpty {
            // Show top popular emojis and trending GIFs if query is empty
            matches = Array(EmojiDatabase.shared.allEmojis.prefix(4))
            gifMatches = GifService.shared.getQuickSuggestions(for: "", limit: 3)
            selectedIndex = 0
            updateUI()
        } else {
            let lowerQuery = currentQuery.lowercased()
            matches = EmojiDatabase.shared.allEmojis.filter { item in
                item.shortcode.lowercased().contains(lowerQuery)
            }
            
            // Sort matches: exact prefix matches first
            matches.sort { a, b in
                let aStarts = a.shortcode.lowercased().hasPrefix(lowerQuery)
                let bStarts = b.shortcode.lowercased().hasPrefix(lowerQuery)
                if aStarts && !bStarts { return true }
                if !aStarts && bStarts { return false }
                return a.shortcode.lowercased() < b.shortcode.lowercased()
            }
            
            // Limit to 4 matches for clean HUD layout
            matches = Array(matches.prefix(4))
            
            // 1. Instant local + custom GIF shortcut suggestions (fast response)
            let customGifs = GifService.shared.getCustomShortcutMatches(for: lowerQuery)
            let quickGifs = GifService.shared.getQuickSuggestions(for: lowerQuery, limit: 3)
            var mergedGifs = customGifs
            for g in quickGifs where !mergedGifs.contains(where: { $0.id == g.id }) {
                mergedGifs.append(g)
            }
            gifMatches = Array(mergedGifs.prefix(3))
            selectedIndex = 0
            updateUI()
            
            // 2. Asynchronous live search from Giphy with slight debounce (150ms)
            let workItem = DispatchWorkItem { [weak self] in
                guard let self = self, self.isTracking, self.currentQuery.lowercased() == lowerQuery else { return }
                
                GifService.shared.searchGifs(query: lowerQuery, provider: .all) { [weak self] liveResults in
                    guard let self = self, self.isTracking, self.currentQuery.lowercased() == lowerQuery else { return }
                    
                    var combined = GifService.shared.getCustomShortcutMatches(for: lowerQuery)
                    for g in liveResults where !combined.contains(where: { $0.id == g.id }) {
                        combined.append(g)
                    }
                    let topResults = Array(combined.prefix(3))
                    if !topResults.isEmpty {
                        self.gifMatches = topResults
                        // Preserve selection index if already browsing
                        if self.selectedIndex >= self.matches.count + self.gifMatches.count {
                            self.selectedIndex = 0
                        }
                        self.updateUI()
                    }
                }
            }
            
            gifSearchWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: workItem)
        }
    }
    
    func updateUI() {
        if !isTracking {
            floatingPanel.hidePanel()
            return
        }
        
        // Render AutocompleteView inside floating panel hosted via NSHostingView
        let hostingView = NSHostingView(rootView: AutocompleteView(
            matches: matches,
            gifMatches: gifMatches,
            selectedIndex: selectedIndex,
            query: currentQuery,
            onSelect: { [weak self] index in
                self?.selectedIndex = index
                self?.insertSelectedEmoji()
            }
        ))
        
        floatingPanel.show(at: caretPosition, content: hostingView)
    }
    
    private func sendBackspace(count: Int) {
        let source = CGEventSource(stateID: .hidSystemState)
        let backspaceKey: CGKeyCode = 51
        
        for _ in 0..<count {
            if let eventDown = CGEvent(keyboardEventSource: source, virtualKey: backspaceKey, keyDown: true) {
                eventDown.post(tap: .cgSessionEventTap)
            }
            if let eventUp = CGEvent(keyboardEventSource: source, virtualKey: backspaceKey, keyDown: false) {
                eventUp.post(tap: .cgSessionEventTap)
            }
            // 2 milliseconds delay ensures the OS event pipeline processes them sequentially
            Thread.sleep(forTimeInterval: 0.002)
        }
    }
    
    private func typeString(_ string: String) {
        let source = CGEventSource(stateID: .hidSystemState)
        let lines = string.components(separatedBy: "\n")

        for (lineIndex, line) in lines.enumerated() {
            if !line.isEmpty {
                let utf16Chars = Array(line.utf16)
                let chunkSize = 16 // CGEvent.keyboardSetUnicodeString truncates strings over ~20 UTF-16 units
                var offset = 0
                while offset < utf16Chars.count {
                    let end = min(offset + chunkSize, utf16Chars.count)
                    var chunk = Array(utf16Chars[offset..<end])

                    if let eventDown = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true) {
                        eventDown.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: &chunk)
                        eventDown.post(tap: .cgSessionEventTap)
                    }
                    if let eventUp = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) {
                        eventUp.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: &chunk)
                        eventUp.post(tap: .cgSessionEventTap)
                    }
                    offset = end
                    if offset < utf16Chars.count {
                        Thread.sleep(forTimeInterval: 0.002)
                    }
                }
            }

            if lineIndex < lines.count - 1 {
                let returnKey: CGKeyCode = 36
                if let retDown = CGEvent(keyboardEventSource: source, virtualKey: returnKey, keyDown: true) {
                    retDown.post(tap: .cgSessionEventTap)
                }
                if let retUp = CGEvent(keyboardEventSource: source, virtualKey: returnKey, keyDown: false) {
                    retUp.post(tap: .cgSessionEventTap)
                }
                Thread.sleep(forTimeInterval: 0.002)
            }
        }
    }
    
    private func triggerEmojiPicker() {
        let source = CGEventSource(stateID: .hidSystemState)
        let flags: CGEventFlags = [.maskControl, .maskCommand]
        let spaceKey: CGKeyCode = 49 // Space bar is 49 (0x31)
        
        if let keyDown = CGEvent(keyboardEventSource: source, virtualKey: spaceKey, keyDown: true) {
            keyDown.flags = flags
            keyDown.post(tap: .cgSessionEventTap)
        }
        
        if let keyUp = CGEvent(keyboardEventSource: source, virtualKey: spaceKey, keyDown: false) {
            keyUp.flags = flags
            keyUp.post(tap: .cgSessionEventTap)
        }
    }
    
    private func detectCaretPositionAsync() {
        // Safe, instantaneous mouse fallback
        let mouseLoc = NSEvent.mouseLocation
        self.caretPosition = CGPoint(x: mouseLoc.x, y: mouseLoc.y)
        
        // Asynchronously query target text area caret coordinates to avoid event tap callback timeout locks
        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            guard let self = self else { return }
            let rect = self.getCaretScreenPosition()
            
            DispatchQueue.main.async {
                if let caretRect = rect {
                    self.caretPosition = CGPoint(x: caretRect.origin.x + caretRect.width / 2, y: caretRect.origin.y)
                }
                // Force UI update once coordinates are established
                self.updateUI()
            }
        }
    }
    
    // Core caret tracking using Accessibility APIs
    private func getCaretScreenPosition() -> CGRect? {
        let systemWideElement = AXUIElementCreateSystemWide()
        var focusedElement: AnyObject?
        
        let error = AXUIElementCopyAttributeValue(systemWideElement, kAXFocusedUIElementAttribute as CFString, &focusedElement)
        guard error == .success, focusedElement != nil else {
            return nil
        }
        let element = focusedElement as! AXUIElement
        
        var selectedRangeValue: AnyObject?
        let rangeError = AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &selectedRangeValue)
        guard rangeError == .success, let rangeValue = selectedRangeValue else {
            return nil
        }
        
        var boundsValue: AnyObject?
        let boundsError = AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, rangeValue, &boundsValue)
        if boundsError == .success, boundsValue != nil {
            let bounds = boundsValue as! AXValue
            var rect = CGRect.zero
            if AXValueGetValue(bounds, .cgRect, &rect) {
                // Accessibility coordinates are Y-down (origin top-left).
                // Convert to AppKit screen coordinates (origin bottom-left).
                if let mainScreen = NSScreen.screens.first {
                    let screenHeight = mainScreen.frame.size.height
                    rect.origin.y = screenHeight - rect.origin.y - rect.size.height
                }
                return rect
            }
        }
        
        return nil
    }
}
