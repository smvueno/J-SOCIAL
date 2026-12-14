# J-Social Color & Theme Rules

## Purpose

This document defines how J-Social should use its colors across the macOS app. It is written as a practical brief for designers and AI coding agents.

J-Social should feel **native, calm, premium, and modern**, not like a bright rainbow dashboard. The colorful ribbon in the icon is the brand signature. Most of the interface should stay neutral and quiet so people, messages, profile pictures, and service icons remain easy to read.

The visual character is:

- Warm rather than cold
- Dark graphite and soft porcelain rather than blue-gray
- Colorful only where it communicates action, identity, activity, or status
- Spacious, simple, and Mac-like
- No blue as a general interface accent

---

## Brand colors

The J-Social ribbon moves from pink at the top to lime at the bottom.

| Name | Color | Meaning / preferred use |
|---|---|---|
| J-Social Pink | `#F735B2` | Main brand color; the strongest identity and primary action color |
| Coral | `#FF6551` | Friendly action color; important selections and sent-message gradient |
| Orange | `#FF9E24` | Activity, warmth, progress, normal unread state |
| Yellow | `#E9E934` | Attention and highlights; use in small amounts only |
| Lime | `#87E734` | Positive state, online/connected/healthy status |
| Black | `#000000` | Icon background only; do not make ordinary app panels pure black |

### The official brand gradient

Use this only for special J-Social moments, not as a general page background.

```text
Top → bottom:
Pink #F735B2
Coral #FF6551
Orange #FF9E24
Yellow #E9E934
Lime #87E734
```

Equivalent gradient definition:

```css
linear-gradient(
  to bottom,
  #F735B2 0%,
  #FF6551 30%,
  #FF9E24 56%,
  #E9E934 78%,
  #87E734 100%
)
```

For horizontal controls such as a primary button, use only the first two or three warm colors:

```css
linear-gradient(90deg, #F735B2 0%, #FF6551 55%, #FF9E24 100%)
```

Do not put the full pink-to-lime rainbow gradient behind long text, chat lists, settings pages, or large content areas.

---

## Theme foundations

The app must support light and dark mode as equal, intentional designs. It should follow the macOS appearance setting by default, with an optional manual choice in Settings.

### Dark theme

Dark mode is J-Social's strongest visual home. It should be near-black but not harsh pure black.

| Interface part | Color | Rule |
|---|---:|---|
| Main window background | `#0C0B0C` | Base behind all content |
| Sidebar / secondary panel | `#151416` | Slightly lifted from the main background |
| Raised card / popover / composer | `#1D1B1D` | Use for things that sit above the page |
| Hovered row / pressed neutral control | `#282528` | Use briefly and quietly |
| Borders and separators | `#302D30` | Thin and subtle; never bright white |
| Main text | `#F7F2F4` | Names, headings, important content |
| Secondary text | `#AAA3A7` | Previews, timestamps, supporting labels |
| Quiet text | `#716B70` | Low-priority metadata only |

### Light theme

Light mode should be warm porcelain, not clinical white and not cool blue-gray.

| Interface part | Color | Rule |
|---|---:|---|
| Main window background | `#FFF9F7` | Base behind all content |
| Sidebar / secondary panel | `#FFFFFF` | Clean surface for conversations and navigation |
| Raised card / popover / composer | `#FFF1EC` | Soft warm elevation |
| Hovered row / pressed neutral control | `#FBE6E0` | Quiet, warm interaction feedback |
| Borders and separators | `#EBDDD8` | Thin and low contrast |
| Main text | `#251F22` | Names, headings, important content |
| Secondary text | `#70666A` | Previews, timestamps, supporting labels |
| Quiet text | `#9B8F93` | Low-priority metadata only |

### Light-mode accent versions

The original icon colors are very vivid. On a pale background, use these slightly deeper colors for small controls and text so they stay readable.

| Name | Color | Use in light mode |
|---|---:|---|
| Deep Pink | `#DE218F` | Primary action, active tab, main badge |
| Deep Coral | `#EA4D3C` | Sent-message bubble / selection accent |
| Deep Orange | `#E98513` | Activity / normal unread |
| Deep Yellow | `#B9B919` | Highlight only; not ordinary text |
| Deep Lime | `#5DAA28` | Online / success / connected |

---

## Color usage rules

### 1. Keep most of the interface neutral

At least 80–90% of the screen should use the neutral theme colors: graphite in dark mode and warm white/peach in light mode.

Do not make every list item, message, sidebar section, or button colorful. Color becomes premium when it is scarce and purposeful.

### 2. Pink is the main J-Social action color

Use pink for the most important action on a screen.

Good uses:

- Main “New message” or “Add service” button
- Active navigation indicator
- Selected workspace accent
- Primary toggle when switched on
- Keyboard-focus ring for the main action

Avoid using pink for errors or warnings. Unread count badges use native macOS system red (not pink); see Conversation list.

### 3. Coral and orange represent activity

Good uses:

- Your own outgoing message bubbles
- A selected conversation background tint
- Progress and active syncing
- Normal unread messages
- Small notification accents

Outgoing messages may use a restrained coral-to-orange gradient. If this reduces readability, use a flat coral background instead.

### 4. Lime means positive or connected

Lime is reserved for clearly positive states.

Good uses:

- Online presence dot
- Service connected successfully
- Sync completed
- Confirmed / success state
- Availability indicator

Do not use lime for ordinary buttons, decorative headings, or large blocks of color.

### 5. Yellow means attention, not decoration

Yellow is bright and should be rare.

Good uses:

- A small “needs attention” dot
- A temporary notice
- A subtle highlight in the brand gradient

Never use yellow as the color of ordinary body text. Do not use yellow for errors.

### 6. Red is reserved for destructive actions

Use a separate red for destructive or failed states so coral keeps its friendly meaning.

```text
Error / destructive: #EF4444
Error background in dark mode: #3A171A
Error background in light mode: #FDEBEC
```

Examples: Delete account, disconnect service, failed message delivery, serious authentication problem.

### 7. Use color together with words or symbols

Do not rely on color alone to explain a state. For example, a lime dot should also have the label “Connected” when the meaning matters. A red warning should include an icon and clear message.

---

## Practical component rules

### Window, sidebar, and panels

- Use the main background for the center conversation area.
- Make the sidebar one subtle step raised or lowered from the main area.
- Use borders sparingly; thin dividers are enough.
- Prefer spacing and surface contrast over heavy borders.
- Avoid large drop shadows in the main app window. Use small, soft shadows only for floating menus and popovers.

### Top bar

- Keep the top bar neutral and visually quiet.
- Do not put a rainbow gradient across the top bar.
- Use a small pink active indicator, a slim coral line, or the ribbon mark as brand recognition.
- Standard macOS traffic-light controls should remain normal macOS colors.

### Conversation list

- Profile images should be the strongest color in the list, because people should be easy to scan.
- The selected conversation should use a soft tint, not a bright solid background.
- In dark mode: selected row = `#282528`, with a 3–4 px pink or coral bar at the left.
- In light mode: selected row = `#FFF1EC`, with a 3–4 px deep-pink or deep-coral bar at the left.
- Unread count badges use native macOS system red (matches Dock/notifications), with white text — not brand pink.

### Chat messages

- Incoming message bubbles: neutral surface color only.
- Outgoing message bubbles: coral-to-orange gradient, or flat coral for compact/low-contrast cases.
- Keep text in outgoing bubbles close to white: `#FFFFFF`.
- Use rounded message bubbles, but do not make them overly glossy.
- Do not use the full five-color brand gradient on messages.

### Buttons

- One primary button per visible area should use pink or the short pink-to-coral/orange gradient.
- Secondary buttons should be neutral surfaces with text in the standard text color.
- Destructive buttons should be red, not coral or pink.
- Success confirmation buttons may use lime only when the action specifically confirms a positive state.

### Icons

- Default icons use secondary text color.
- Hovered icons use main text color.
- Active icons use pink.
- Status icons can use lime, orange, or red according to their defined meaning.
- Do not color every toolbar icon.

### Profile images and service icons

- Real profile images should retain their original colors.
- Place them on neutral backgrounds so the UI does not compete with them.
- If a profile image cannot load, use a quiet neutral placeholder with a small pink, coral, orange, yellow, or lime accent chosen consistently from the person/service identity.

---

## Reflections, gradients, and depth

### Chat-bubble reflection

The J-Social icon’s bubble has a gentle internal light reflection, not a hard white shine.

Use the same idea in the app only for special objects:

- The J-Social logo mark
- Large empty-state illustrations
- A service-connection success card
- A carefully designed onboarding panel

Do not add glossy reflections to normal buttons, message bubbles, lists, or every card.

### Depth

- Use subtle surface changes first: one neutral shade lighter or darker.
- Use shadows only for objects that float above other content, such as menus, modals, and popovers.
- Keep shadows soft, dark, and low-opacity in dark mode.
- Keep shadows warm gray and very light in light mode.
- Avoid glassmorphism blur, heavy glow, chrome effects, and strong bevels.

---

## Do and do not

### Do

- Use calm graphite and warm off-white as the app’s main visual space.
- Use pink as the recognizable main action color.
- Use lime only for connected, successful, or online states.
- Use the colorful gradient as a reward: a primary action, selected state, brand mark, or your outgoing messages.
- Keep interaction states clear in both themes.
- Check every colored text label for readability on its background.

### Do not

- Do not introduce generic blue links, blue selected rows, or blue toggles.
- Do not use the full rainbow gradient as a page, sidebar, or chat background.
- Do not make all controls colorful.
- Do not use coral for destructive actions.
- Do not use yellow as small text on a light surface.
- Do not use pure white panels against pure black panels throughout the app; keep the neutral layers gentle.
- Do not change the meaning of status colors from one screen to another.

---

## Short instruction for AI agents

When designing or coding J-Social UI:

> Build a calm native macOS chat interface using warm neutral surfaces. Dark mode uses near-black graphite layers; light mode uses warm porcelain and pale peach layers. Do not use blue as an interface accent. Pink is the main brand and primary-action color. Coral/orange show active conversation and outgoing messages. Lime is only for positive, connected, or online states. Yellow is rare and means attention. Red is only for errors and destructive actions. Keep most of the screen neutral; reserve the pink-to-coral-to-orange gradient, and especially the full ribbon gradient, for special brand moments. Ensure text and important controls remain easy to read in both light and dark modes.
