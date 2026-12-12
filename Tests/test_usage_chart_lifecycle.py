"""Run with: python3 Tests/test_usage_chart_lifecycle.py"""

from pathlib import Path
import re


views = Path(__file__).resolve().parents[1] / "MioWidget/Views"
switcher = (views / "Tabs/Home/UsageChartSwitcher.swift").read_text()
source = (views / "Components/Charts/UsageChartCards.swift").read_text()

for period in ("monthly", "daily"):
    assert re.search(
        rf"case \.{period}:\s*UsageChartCard\(period: period, services: {period}, points: {period}ChartPoints,",
        switcher,
    ), f"{period}: must use the shared usage chart card"

card = source.split("struct UsageChartCard", 1)[1].split("\nextension ", 1)[0]
assert ".animateChartBars($animateBars, token: state.animationToken)" in card
animation = source.split("func animateChartBars(", 1)[1]
on_appear = re.search(r"\.onAppear\s*\{([^{}]*)\}", animation)
assert on_appear and "triggerBarAnimation()" in on_appear[1], (
    "Reappearing with unchanged cached data must restart the bars independently of token changes"
)

print("Monthly and daily chart appearance checks passed")
