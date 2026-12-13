# LUMI AI — Glass UI Design Notes

## Visual direction
- Midnight navy base with cyan/indigo ambient lighting and a subtle atmospheric grid.
- Frosted-glass sidebar using `BackdropFilter`, translucent layered gradients, fine borders, and soft depth shadows.
- Context-aware sidebar sections for staged files, processing, completed results, assistant mode, recent threads, primary actions, and upcoming modes.
- Responsive directional positioning for Arabic RTL and English LTR.
- Glass treatment for the composer, user message surfaces, action chips, quick actions, and modal surfaces.

## Interaction principles
- The side panel opens from the reading direction's trailing edge and closes through its close control or blurred scrim.
- File actions call the existing summarize/extract handlers.
- Conversation rows continue to load and delete the existing thread objects.
- Settings, new-chat, copy, and result navigation retain their existing callbacks.
- Reduced-motion preferences remain respected by the existing mascot animation controller.

## Verification status
Static source delimiter checks and archive integrity checks can be performed in this environment. Flutter analyze, widget tests, golden tests, and Android release build require a Flutter/Android SDK environment and must be run before publishing.
