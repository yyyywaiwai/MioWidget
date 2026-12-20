"""Run with: python3 Tests/test_usage_refresh_actions.py"""

from pathlib import Path
import re


app = Path(__file__).resolve().parents[1] / "MioWidget"
usage = (app / "Views/Tabs/Usage/UsageListTab.swift").read_text()
dashboard = (app / "Views/Tabs/Home/HomeDashboardTab.swift").read_text()
sources = "\n".join(path.read_text() for path in app.rglob("*.swift"))

# The member-site request is never part of tab selection, launch or pull-to-refresh.
history = r"\brefresh\(\s*\.history\s*\)"
assert len(re.findall(history, sources)) == 1, "Only one action should request the 30-day table"
assert re.search(r"Button\s*\{\s*Task\s*\{\s*await viewModel\." + history, usage), (
    "The 30-day table must be requested by an explicit button"
)
assert len(re.findall(r"\.refreshUsageHistory\(", sources)) == 1, (
    "Do not fetch the 30-day table outside the coordinated refresh"
)

# A picker can show all lines; never resolve the target from the picker or row index.
assert re.search(r"\.highSpeed\(\s*lineID:\s*info\.id\s*,", dashboard), (
    "Each switch must target the line shown on its own card"
)

widgets = app.parent / "RemainingDataWidget"
speed = (widgets / "WidgetHighSpeedToggle.swift").read_text()
assert ".toggleStyle(.switch)" not in speed, "The system switch renders as a prohibited symbol in WidgetKit"
assert ".toggleStyle(WidgetSwitchStyle(" in speed and "configuration.isOn" in speed, (
    "The widget switch must draw its current state without a UIKit control"
)
assert re.search(
    r"Toggle\(\s*isOn:\s*enabled,\s*intent:\s*SetWidgetHighSpeedIntent\("
    r"\s*lineID:\s*service\.id,\s*enabled:\s*!enabled", speed
), "The switch must display the current value and request its opposite for the same line"
assert "Button(intent: RefreshWidgetIntent())" in speed, "Unknown states must offer refresh only"
assert ".invalidatableContent()" not in speed, "The recovery button must remain tappable on the home screen"
assert '"失敗"' not in speed and "切替制限中" in speed and "再取得" in speed, (
    "Explain whether to wait or to refresh the high-speed state"
)
for view in ("RemainingDataHomeViews", "MioAnnouncementsWidget", "MioHighSpeedWidget"):
    assert "WidgetHighSpeedToggle(" in (widgets / f"{view}.swift").read_text(), (
        f"{view} must use the shared switch"
    )

bundle = (widgets / "RemainingDataWidget.swift").read_text()
assert re.search(r"#available\(\s*iOS 18\.0\s*,\s*\*\s*\)\s*\{\s*MioHighSpeedControl\(\)", bundle), (
    "Control Center toggle must be registered for iOS 18+"
)
control = (widgets / "MioHighSpeedControl.swift").read_text()
assert "ControlWidgetToggle(" in control and ".privacySensitive()" in control, (
    "Control Center toggle must use ControlWidgetToggle and redact on locked devices"
)
control_intent = (widgets / "SetControlHighSpeedIntent.swift").read_text()
assert "SetValueIntent" in control_intent and ".requiresAuthentication" in control_intent, (
    "Control Center toggle intent must conform to SetValueIntent and require authentication"
)
widget_update = (app.parent / "Shared/WidgetUpdate.swift").read_text()
assert "ControlCenter.shared.reloadControls(ofKind: WidgetKind.highSpeedControl)" in widget_update, (
    "Shared updates must reload the Control Center toggle"
)
shortcut_speed = (app / "SetHighSpeedIntent.swift").read_text()
assert "struct SetHighSpeedIntent: AppIntent" in shortcut_speed and "setHighSpeedFromShortcut(" in shortcut_speed, (
    "Shortcuts action must switch high-speed through coordinated WidgetRefreshService"
)
shortcuts_provider = (app / "RefreshDataIntent.swift").read_text()
assert "AppShortcut(intent: SetHighSpeedIntent()" in shortcuts_provider, (
    "AppShortcutsProvider must expose high-speed switching"
)

root = (app / "ContentView.swift").read_text()
assert ".alert(HighSpeedError.alertTitle" in root, "Speed errors must not be shown as a generic refresh banner"
assert 'systemImage: "bell"' in root and "MioAnnouncementsSheet(" in root, (
    "The home toolbar opens the announcements sheet"
)
assert "MioAnnouncements" not in dashboard, "Do not place the news feed below the chart"

print("Manual 30-day history, per-line speed switch and home announcement checks passed")
