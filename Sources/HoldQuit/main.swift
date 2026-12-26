import AppKit

let app = NSApplication.shared
#if DEBUG
if try CommunityPreviews.renderIfRequested() { exit(0) }
if TestHooks.renderSnapshots() || TestHooks.playEffects() { exit(0) }
#endif
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
