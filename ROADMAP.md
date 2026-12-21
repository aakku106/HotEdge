# HotEdge Roadmap

This roadmap records the project's direction and areas it may explore; it is
not a delivery schedule or a promise that every exploratory item will be
implemented. Priorities may change based on user feedback, technical
feasibility and available hardware for testing.

## Next major update

Maintainer Aakku106 (Adarasha Gaihre) wants HotEdge to feel as native to macOS
as an app Apple might make. The next major update is expected to focus primarily
on UI and UX rather than adding new features.

- **Comprehensive Settings redesign.** Reorganize the settings and redesign
  their presentation and interactions to closely follow macOS System Settings,
  making the experience feel familiar and at home on macOS.

## Ongoing priorities

- **Reliability and compatibility.** Keep gestures, media control and settings
  dependable across supported macOS versions, especially where HotEdge relies
  on undocumented system APIs.
- **Local privacy.** Keep the shipped app free of network connections,
  analytics, telemetry, accounts and automatic update checks. Continue to make
  permissions and local data use clear.
- **Regression coverage.** Add focused automated tests for behavior changes,
  and use real-hardware testing for trackpad-specific behavior that cannot be
  fully represented in unit tests.

## Areas to explore

- **Magic Mouse support.** Investigate whether edge gestures can work
  reliably on Magic Mouse devices. Device-specific geometry and real-hardware
  validation are likely required.
- **Settings and documentation polish.** Review settings explanations and
  setup guidance for clarity, particularly around permissions and gesture
  behavior.

There are no release dates attached to these items. Feature requests and
reproducible bug reports help guide what is considered next.
