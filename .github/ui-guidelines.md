# 🎨 UI/UX Guidelines for This macOS App

This document provides design and interface guidelines for building and maintaining a macOS app that aligns with Apple's [Human Interface Guidelines (HIG)](https://developer.apple.com/design/human-interface-guidelines/).

Use this document during feature development, UI design, code reviews, and when preparing the app for submission to the App Store.

---

## ✅ Design Principles

- **Clarity**: Make UI elements and interactions easy to understand. Use standard labels and intuitive icons.
- **Consistency**: Stick to Apple system conventions (menus, keyboard shortcuts, window layouts).
- **Feedback**: Every user action should provide visual or auditory confirmation.
- **Flexibility**: Support different window sizes, light/dark mode, and localization.
- **Efficiency**: Minimize steps needed to perform tasks. Avoid redundant actions or information.
- **Aesthetic Integrity**: Match macOS design language (transparency, depth, vibrancy).

---

## 🧱 UI Components Checklist

### Controls

- [ ] Use system-provided controls (buttons, sliders, checkboxes, etc.)
- [ ] Do not reinvent standard widgets unless necessary.
- [ ] Interactive elements provide feedback (hover, click, focus states).

### Typography

- [ ] Use San Francisco (system fonts).
- [ ] Respect dynamic type / accessibility settings.
- [ ] Maintain consistent font sizes and styles.

### Colors

- [ ] Use semantic system colors (e.g., `.label`, `.secondaryBackground`) instead of hardcoded colors.
- [ ] Test for sufficient contrast (especially in dark mode).
- [ ] Avoid excessive saturation or color misuse.

### Layout

- [ ] UI scales and adapts to window resizing.
- [ ] Use Auto Layout or SwiftUI layout principles for consistency.
- [ ] Avoid fixed widths where possible.

### Icons & Images

- [ ] Use SF Symbols when possible.
- [ ] Custom icons should be pixel-perfect and provided in all required resolutions.
- [ ] Avoid text within icons unless absolutely necessary.

---

## 🌗 Appearance Support

- [ ] Fully supports Light and Dark modes.
- [ ] Uses system background materials (vibrancy/transparency) where appropriate.
- [ ] Avoid hardcoded background/foreground colors.

---

## 🌍 Localization & Accessibility

- [ ] All visible strings are localizable.
- [ ] UI is navigable via keyboard.
- [ ] Fully supports VoiceOver.
- [ ] Adequate contrast ratio (minimum 4.5:1 for text).
- [ ] No color used as the only means of conveying information.

---

## 💡 UX & Interaction

- [ ] Logical navigation hierarchy.
- [ ] Common keyboard shortcuts implemented (⌘S, ⌘Z, etc.).
- [ ] Provides Undo/Redo where applicable.
- [ ] Provides visual or haptic feedback for key actions.
- [ ] Minimizes use of modal views unless strictly necessary.

---

## 📦 App Submission Requirements

- [ ] App Icon (`.icns`) is included in all required sizes.
- [ ] Launch image (if used) is clean and not over-branded.
- [ ] Screenshots provided in required macOS dimensions (e.g., 1280x800, 1440x900).
- [ ] Supports App Sandbox and uses appropriate entitlements.
- [ ] Metadata fields filled: app name, description, keywords, support & marketing URLs.
- [ ] Privacy practices disclosed in App Store Connect.
- [ ] App has been tested on the latest version of macOS.

---

## 🚀 Review Checklist (Use in PRs)

Before merging a new UI component or screen:

- [ ] Adheres to Apple's Human Interface Guidelines
- [ ] Responsive and resizable UI
- [ ] All text localizable
- [ ] Light and Dark mode tested
- [ ] Keyboard accessible
- [ ] Icons/images provided in proper resolutions
- [ ] Avoids UI bugs on different screen sizes or configurations

---

## 🔗 Reference

- [Apple Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/)
- [SF Symbols](https://developer.apple.com/sf-symbols/)
- [App Store Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)

---
