# Design System Inspired by Apple

This document unifies two authoritative sources:

1. **Apple.com marketing design language** — the typographic system, color palette, and voice that present products as cinematic sculptures.
2. **Apple Human Interface Guidelines (macOS)** — the rules that govern windows, materials, sidebars, toolbars, controls, keyboard behavior, and accessibility for native desktop apps.

Apple Container Desktop is a **native macOS app**. Everyday chrome — sidebars, toolbars, windows, controls — follows HIG first. The Apple.com marketing aesthetic appears only during "brand moments": Onboarding, About, Welcome, Release Notes, and the hero slot of empty states. The two languages coexist — the principles of typography, color, and whitespace are the same; only scale and density change with context.

> **Precedence rule**: when HIG and the marketing aesthetic conflict inside chrome or controls, **HIG wins**. Marketing-scale type, 980px pill CTAs, and full-bleed black/white sections are reserved for brand moments only.

---

# Part I. Brand Foundation — Apple.com Marketing Design

## 1. Visual Theme & Atmosphere

Apple's website is a masterclass in controlled drama — vast expanses of pure black and near-white serve as cinematic backdrops for products that are photographed as if they were sculptures in a gallery. The design philosophy is reductive to its core: every pixel exists in service of the product, and the interface itself retreats until it becomes invisible. This is not minimalism as aesthetic preference; it is minimalism as reverence for the object.

The typography anchors everything. San Francisco (SF Pro Display for large sizes, SF Pro Text for body) is Apple's proprietary typeface, engineered with optical sizing that automatically adjusts letterforms depending on point size. At display sizes (56px), weight 600 with a tight line-height of 1.07 and subtle negative letter-spacing (-0.28px) creates headlines that feel machined rather than typeset — precise, confident, and unapologetically direct. At body sizes (17px), the tracking loosens slightly (-0.374px) and line-height opens to 1.47, creating a reading rhythm that is comfortable without ever feeling slack.

The color story is starkly binary. Product sections alternate between pure black (`#000000`) backgrounds with white text and light gray (`#f5f5f7`) backgrounds with near-black text (`#1d1d1f`). This creates a cinematic pacing — dark sections feel immersive and premium, light sections feel open and informational. The only chromatic accent is Apple Blue (`#0071e3`), reserved exclusively for interactive elements: links, buttons, and focus states. This singular accent color in a sea of neutrals gives every clickable element unmistakable visibility.

**Key Characteristics:**
- SF Pro Display/Text with optical sizing — letterforms adapt automatically to size context
- Binary light/dark section rhythm: black (`#000000`) alternating with light gray (`#f5f5f7`)
- Single accent color: Apple Blue (`#0071e3`) reserved exclusively for interactive elements
- Product-as-hero photography on solid color fields — no gradients, no textures, no distractions
- Extremely tight headline line-heights (1.07-1.14) creating compressed, billboard-like impact
- Full-width section layout with centered content — the viewport IS the canvas
- Pill-shaped CTAs (980px radius) creating soft, approachable action buttons
- Generous whitespace between sections allowing each product moment to breathe

**When to apply in Apple Container Desktop**: Onboarding, About window, Release Notes modal, hero placeholders inside empty lists. **Never in everyday chrome.**

## 2. Color Palette & Roles

### Primary
- **Pure Black** (`#000000`): Hero section backgrounds, immersive product showcases. The darkest canvas for the brightest products.
- **Light Gray** (`#f5f5f7`): Alternate section backgrounds, informational areas. Not white — the slight blue-gray tint prevents sterility.
- **Near Black** (`#1d1d1f`): Primary text on light backgrounds, dark button fills. Slightly warmer than pure black for comfortable reading.

### Interactive
- **Apple Blue** (`#0071e3`): `--sk-focus-color`, primary CTA backgrounds, focus rings. The ONLY chromatic color in the interface.
- **Link Blue** (`#0066cc`): `--sk-body-link-color`, inline text links. Slightly darker than Apple Blue for text-level readability.
- **Bright Blue** (`#2997ff`): Links on dark backgrounds. Higher luminance for contrast on black sections.

### Text
- **White** (`#ffffff`): Text on dark backgrounds, button text on blue/dark CTAs.
- **Near Black** (`#1d1d1f`): Primary body text on light backgrounds.
- **Black 80%** (`rgba(0, 0, 0, 0.8)`): Secondary text, nav items on light backgrounds. Slightly softened.
- **Black 48%** (`rgba(0, 0, 0, 0.48)`): Tertiary text, disabled states, carousel controls.

### Surface & Dark Variants
- **Dark Surface 1** (`#272729`): Card backgrounds in dark sections.
- **Dark Surface 2** (`#262628`): Subtle surface variation in dark contexts.
- **Dark Surface 3** (`#28282a`): Elevated cards on dark backgrounds.
- **Dark Surface 4** (`#2a2a2d`): Highest dark surface elevation.
- **Dark Surface 5** (`#242426`): Deepest dark surface tone.

### Button States
- **Button Active** (`#ededf2`): Active/pressed state for light buttons.
- **Button Default Light** (`#fafafc`): Search/filter button backgrounds.
- **Overlay** (`rgba(210, 210, 215, 0.64)`): Media control scrims, overlays.
- **White 32%** (`rgba(255, 255, 255, 0.32)`): Hover state on dark modal close buttons.

### Shadows
- **Card Shadow** (`rgba(0, 0, 0, 0.22) 3px 5px 30px 0px`): Soft, diffused elevation for product cards. Offset and wide blur create a natural, photographic shadow.

### System Semantic Colors (macOS native mapping)
For chrome, use system semantic tokens. Reserve the brand hex values above for "hero accents" only.

| Brand name | macOS semantic (light) | macOS semantic (dark) |
|---|---|---|
| Apple Blue `#0071e3` | `controlAccentColor` (system blue) | `controlAccentColor` |
| Near Black `#1d1d1f` | `labelColor` | `labelColor` |
| Black 80% | `secondaryLabelColor` | `secondaryLabelColor` |
| Black 48% | `tertiaryLabelColor` | `tertiaryLabelColor` |
| Light Gray `#f5f5f7` | `windowBackgroundColor` | `windowBackgroundColor` |
| Dark Surface 1–5 | `controlBackgroundColor` / `underPageBackgroundColor` | same (dark variant automatic) |

> Hard-code custom hex only inside brand moments. Everyday text and controls read semantic colors — SwiftUI's built-in roles (`.primary`, `.secondary`, `.tertiary`, `.tint`) or `Color(nsColor: .labelColor)` for the AppKit tokens — so appearance (light/dark/auto) and the "Increase Contrast" setting propagate automatically.

## 3. Typography Rules

### Font Family
- **Display**: `SF Pro Display`, with fallbacks: `SF Pro Icons, Helvetica Neue, Helvetica, Arial, sans-serif`
- **Body**: `SF Pro Text`, with fallbacks: `SF Pro Icons, Helvetica Neue, Helvetica, Arial, sans-serif`
- SF Pro Display is used at 20px and above; SF Pro Text is optimized for 19px and below.

### Hierarchy (Marketing / Brand)

| Role | Font | Size | Weight | Line Height | Letter Spacing | Notes |
|------|------|------|--------|-------------|----------------|-------|
| Display Hero | SF Pro Display | 56px (3.50rem) | 600 | 1.07 (tight) | -0.28px | Product launch headlines, maximum impact |
| Section Heading | SF Pro Display | 40px (2.50rem) | 600 | 1.10 (tight) | normal | Feature section titles |
| Tile Heading | SF Pro Display | 28px (1.75rem) | 400 | 1.14 (tight) | 0.196px | Product tile headlines |
| Card Title | SF Pro Display | 21px (1.31rem) | 700 | 1.19 (tight) | 0.231px | Bold card headings |
| Sub-heading | SF Pro Display | 21px (1.31rem) | 400 | 1.19 (tight) | 0.231px | Regular card headings |
| Nav Heading | SF Pro Text | 34px (2.13rem) | 600 | 1.47 | -0.374px | Large navigation headings |
| Sub-nav | SF Pro Text | 24px (1.50rem) | 300 | 1.50 | normal | Light sub-navigation text |
| Body | SF Pro Text | 17px (1.06rem) | 400 | 1.47 | -0.374px | Standard reading text |
| Body Emphasis | SF Pro Text | 17px (1.06rem) | 600 | 1.24 (tight) | -0.374px | Emphasized body text, labels |
| Button Large | SF Pro Text | 18px (1.13rem) | 300 | 1.00 (tight) | normal | Large button text, light weight |
| Button | SF Pro Text | 17px (1.06rem) | 400 | 2.41 (relaxed) | normal | Standard button text |
| Link | SF Pro Text | 14px (0.88rem) | 400 | 1.43 | -0.224px | Body links, "Learn more" |
| Caption | SF Pro Text | 14px (0.88rem) | 400 | 1.29 (tight) | -0.224px | Secondary text, descriptions |
| Caption Bold | SF Pro Text | 14px (0.88rem) | 600 | 1.29 (tight) | -0.224px | Emphasized captions |
| Micro | SF Pro Text | 12px (0.75rem) | 400 | 1.33 | -0.12px | Fine print, footnotes |
| Micro Bold | SF Pro Text | 12px (0.75rem) | 600 | 1.33 | -0.12px | Bold fine print |
| Nano | SF Pro Text | 10px (0.63rem) | 400 | 1.47 | -0.08px | Legal text, smallest size |

### Principles
- **Optical sizing as philosophy**: SF Pro automatically switches between Display and Text optical sizes. Display versions have wider letter spacing and thinner strokes optimized for large sizes; Text versions are tighter and sturdier for small sizes. The font literally changes its DNA based on context.
- **Weight restraint**: The scale spans 300 (light) to 700 (bold), but most text lives at 400 (regular) and 600 (semibold). Weight 300 appears only on large decorative text. Weight 700 is rare, used only for bold card titles.
- **Negative tracking at all sizes**: Unlike most systems that only track headlines, Apple applies subtle negative letter-spacing even at body sizes (-0.374px at 17px, -0.224px at 14px, -0.12px at 12px). This creates universally tight, efficient text.
- **Extreme line-height range**: Headlines compress to 1.07 while body text opens to 1.47, and some button contexts stretch to 2.41. This dramatic range creates clear visual hierarchy through rhythm alone.

> **macOS native body is 13px**. The 17px Body above is for marketing/hero prose. Inside lists, toolbars, and forms, use the **§19.4 macOS Dynamic Type** scale instead.

## 4. Component Stylings (Marketing Modules)

### Buttons

**Primary Blue (CTA)**
- Background: `#0071e3` (Apple Blue)
- Text: `#ffffff`
- Padding: 8px 15px
- Radius: 8px
- Border: 1px solid transparent
- Font: SF Pro Text, 17px, weight 400
- Hover: background brightens slightly
- Active: `#ededf2` background shift
- Focus: `2px solid var(--sk-focus-color, #0071E3)` outline
- Use: Primary call-to-action ("Buy", "Shop iPhone")

**Primary Dark**
- Background: `#1d1d1f`
- Text: `#ffffff`
- Padding: 8px 15px
- Radius: 8px
- Font: SF Pro Text, 17px, weight 400
- Use: Secondary CTA, dark variant

**Pill Link (Learn More / Shop)**
- Background: transparent
- Text: `#0066cc` (light bg) or `#2997ff` (dark bg)
- Radius: 980px (full pill)
- Border: 1px solid `#0066cc`
- Font: SF Pro Text, 14px-17px
- Hover: underline decoration
- Use: "Learn more" and "Shop" links — the signature Apple inline CTA

**Filter / Search Button**
- Background: `#fafafc`
- Text: `rgba(0, 0, 0, 0.8)`
- Padding: 0px 14px
- Radius: 11px
- Border: 3px solid `rgba(0, 0, 0, 0.04)`
- Focus: `2px solid var(--sk-focus-color, #0071E3)` outline
- Use: Search bars, filter controls

**Media Control**
- Background: `rgba(210, 210, 215, 0.64)`
- Text: `rgba(0, 0, 0, 0.48)`
- Radius: 50% (circular)
- Active: scale(0.9), background shifts
- Focus: `2px solid var(--sk-focus-color, #0071e3)` outline, white bg, black text
- Use: Play/pause, carousel arrows

### Cards & Containers
- Background: `#f5f5f7` (light) or `#272729`–`#2a2a2d` (dark)
- Border: none (borders are rare in Apple's system)
- Radius: 5px–8px
- Shadow: `rgba(0, 0, 0, 0.22) 3px 5px 30px 0px` for elevated product cards
- Content: centered, generous padding
- Hover: no standard hover state — cards are static, links within them are interactive

### Distinctive Marketing Modules

**Product Hero Module**
- Full-viewport-width section with solid background (black or `#f5f5f7`)
- Product name as the primary headline (SF Pro Display, 56px, weight 600)
- One-line descriptor below in lighter weight
- Two pill CTAs side by side: "Learn more" (outline) and "Buy" / "Shop" (filled)

**Product Grid Tile**
- Square or near-square card on contrasting background
- Product image dominating 60-70% of the tile
- Product name + one-line description below
- "Learn more" and "Shop" link pair at bottom

**Feature Comparison Strip**
- Horizontal scroll of product variants
- Each variant as a vertical card with image, name, and key specs
- Minimal chrome — the products speak for themselves

## 5. Layout Principles (Marketing)

### Spacing System
- Base unit: 8px
- Scale: 2px, 4px, 5px, 6px, 7px, 8px, 9px, 10px, 11px, 14px, 15px, 17px, 20px, 24px
- Notable characteristic: the scale is dense at small sizes (2–11px) with granular 1px increments, then jumps in larger steps. This allows precise micro-adjustments for typography and icon alignment.

### Grid & Container
- Max content width: approximately 980px (the recurring "980px radius" in pill buttons echoes this width)
- Hero: full-viewport-width sections with centered content block
- Product grids: 2–3 column layouts within centered container
- Single-column for hero moments — one product, one message, full attention
- No visible grid lines or gutters — spacing creates implied structure

### Whitespace Philosophy
- **Cinematic breathing room**: Each product section occupies a full viewport height (or close to it). The whitespace between products is not empty — it is the pause between scenes in a film.
- **Vertical rhythm through color blocks**: Rather than using spacing alone to separate sections, Apple uses alternating background colors (black, `#f5f5f7`, white). Each color change signals a new "scene."
- **Compression within, expansion between**: Text blocks are tightly set (negative letter-spacing, tight line-heights) while the space surrounding them is vast. This creates a tension between density and openness.

### Border Radius Scale
- Micro (5px): Small containers, link tags
- Standard (8px): Buttons, product cards, image containers
- Comfortable (11px): Search inputs, filter buttons
- Large (12px): Feature panels, lifestyle image containers
- Full Pill (980px): CTA links ("Learn more", "Shop"), navigation pills
- Circle (50%): Media controls (play/pause, arrows)

## 6. Depth & Elevation (Marketing)

| Level | Treatment | Use |
|-------|-----------|-----|
| Flat (Level 0) | No shadow, solid background | Standard content sections, text blocks |
| Navigation Glass | `backdrop-filter: saturate(180%) blur(20px)` on `rgba(0,0,0,0.8)` | Sticky navigation bar — the glass effect |
| Subtle Lift (Level 1) | `rgba(0, 0, 0, 0.22) 3px 5px 30px 0px` | Product cards, floating elements |
| Media Control | `rgba(210, 210, 215, 0.64)` background with scale transforms | Play/pause buttons, carousel controls |
| Focus (Accessibility) | `2px solid #0071e3` outline | Keyboard focus on all interactive elements |

**Shadow Philosophy**: Apple uses shadow extremely sparingly. The primary shadow (`3px 5px 30px` with 0.22 opacity) is soft, wide, and offset — mimicking a diffused studio light casting a natural shadow beneath a physical object. This reinforces the "product as physical sculpture" metaphor. Most elements have NO shadow at all; elevation comes from background color contrast (dark card on darker background, or light card on slightly different gray).

## 7. Do's and Don'ts

### Do
- Use SF Pro Display at 20px+ and SF Pro Text below 20px — respect the optical sizing boundary
- Apply negative letter-spacing at all text sizes (not just headlines) — Apple tracks tight universally
- Use Apple Blue (`#0071e3`) ONLY for interactive elements — it must be the singular accent
- Alternate between black and light gray (`#f5f5f7`) section backgrounds for cinematic rhythm
- Use 980px pill radius for CTA links — the signature Apple link shape
- Keep product imagery on solid-color fields with no competing visual elements
- Use the translucent dark glass (`rgba(0,0,0,0.8)` + blur) for sticky navigation
- Compress headline line-heights to 1.07–1.14 — Apple headlines are famously tight

### Don't
- Don't introduce additional accent colors — the entire chromatic budget is spent on blue
- Don't use heavy shadows or multiple shadow layers — Apple's shadow system is one soft diffused shadow or nothing
- Don't use borders on cards or containers — Apple almost never uses visible borders (except on specific buttons)
- Don't apply wide letter-spacing to SF Pro — it is designed to run tight at every size
- Don't use weight 800 or 900 — the maximum is 700 (bold), and even that is rare
- Don't add textures, patterns, or gradients to backgrounds — solid colors only
- Don't make the navigation opaque — the glass blur effect is essential to the Apple UI identity
- Don't center-align body text — Apple body copy is left-aligned; only headlines center
- Don't use rounded corners larger than 12px on rectangular elements (980px is for pills only)

## 8. Responsive Behavior (Marketing pages)

### Breakpoints
| Name | Width | Key Changes |
|------|-------|-------------|
| Small Mobile | <360px | Minimum supported, single column |
| Mobile | 360–480px | Standard mobile layout |
| Mobile Large | 480–640px | Wider single column, larger images |
| Tablet Small | 640–834px | 2-column product grids begin |
| Tablet | 834–1024px | Full tablet layout, expanded nav |
| Desktop Small | 1024–1070px | Standard desktop layout begins |
| Desktop | 1070–1440px | Full layout, max content width |
| Large Desktop | >1440px | Centered with generous margins |

> A macOS desktop app is not a fixed-width canvas — the user resizes the window. Design lists and tables for variable widths, and put draggable dividers on sidebars and inspectors (§13).

### Touch Targets
- Primary CTAs: 8px 15px padding creating ~44px touch height
- Navigation links: 48px height with adequate spacing
- Media controls: 50% radius circular buttons, minimum 44×44px
- "Learn more" pills: generous padding for comfortable tapping

> **macOS is pointer-driven**, so click targets may be smaller than the touch standard (typical 22×22pt, dense controls as small as 16×16pt). However, under Full Keyboard Access the focus ring must remain clearly visible — see §20.

---

# Part II. macOS Human Interface Guidelines Adaptation

From here on, the rules apply to everyday chrome and controls in Apple Container Desktop. Every screen except marketing blocks — sidebars, toolbars, lists, tables, forms, inspectors, dialogs — follows this part.

## 9. macOS Platform Principles

Apple's "Designing for macOS" defines the spine of the native desktop experience with these principles:

- **Deference**: The UI yields to content. Decisions surface when needed and disappear by default.
- **Clarity**: Every glyph is legible, every icon recognizable, and every element's purpose obvious. If a piece of text drops below 4.5:1 contrast, fix it immediately.
- **Depth**: Materials (Vibrancy / Liquid Glass) and layering convey information structure. Shadows are rare and soft. Depth comes from background blur and subtle surface-color variation — not from heavy drop shadows.
- **Consistency**: Use shared system components (traffic lights, menu bar, NSToolbar, NSTableView, NSSearchField, sheet). Don't reinvent them.
- **Direct Manipulation**: Drag and drop, in-place rename, toolbar customization — operate directly on the object.
- **User Control**: Respect system-level switches (appearance, reduce motion, reduce transparency). The layout rearranges rather than breaks when the window is resized.
- **Feedback**: Live-follow logs, progress bars, status dots, notification banners. The user never has to guess what is happening.

### Anatomy of a macOS App

```
┌────────────────────────────────────────────────────────────┐ ← Menu Bar (system + app menus)
│  ◀ ● ● ● ─── Title (unified with toolbar) ─── 🔍 … ⚙       │ ← Title bar + Toolbar
├──────────┬─────────────────────────────────────────────────┤
│          │                                                 │
│ Sidebar  │   Content Area                    │ Inspector   │
│ (source  │   (list, detail, logs, …)         │ (optional,  │
│  list)   │                                   │  toggleable)│
│          │                                   │             │
│          │                                   │             │
├──────────┴─────────────────────────────────────────────────┤
│  Status / Path bar (optional)                              │
└────────────────────────────────────────────────────────────┘
```

Apple Container Desktop follows this layout directly: left sidebar (Containers / Images / Volumes / Networks / Environment / Settings) + top toolbar (search, create, quick actions) + central list/detail + an optional right-side Inspector (Container Inspect tabs).

## 10. Windows & Chrome

### 10.1 Traffic Lights (Window Controls)
- Three circles in the top-left: **close / minimize / zoom**. **Never reposition, hide, or replace with custom images.**
- Default offset: `x: 8pt, y: 8pt` (current macOS system value). In SwiftUI, apply `.windowStyle(.hiddenTitleBar)` to the `WindowGroup` (see `Sources/AppleContainerDesktop/App.swift`) and leave at least 78pt of leading clearance so content never overlaps the buttons.
- In an inactive window the three dots dim to gray. On hover the glyphs (×, −, +) appear — the system handles this.
- **Single-window apps still expose all three buttons.** Zoom is not "maximize" — it toggles optimal size.

### 10.2 Title Bar + Toolbar Unification
- Modern macOS apps merge the title bar and toolbar into a **unified titlebar** (`NSWindow.titleVisibility = .hidden`, `titlebarAppearsTransparent = true`).
- Height: **52pt for the unified toolbar** (standard), 38pt in compact mode. Hide the title text and place the current selection's name either at the center of the toolbar or in the leftmost section.
- When scrolling content passes under the toolbar, the toolbar blurs slightly via the **chrome material** (Vibrancy) — Liquid Glass provides this by default.

### 10.3 Window Types

| Type | Purpose | Rules |
|---|---|---|
| **Document Window** | Main app window — container/image lists, project editor | traffic lights + unified toolbar + content; resizable; declare a minimum size |
| **Sheet** | Short, parent-scoped task (run options, volume creation) | slides down from the title bar; modal; moves with parent; two CTAs (Cancel + Primary) |
| **Panel** | Floating utility (palette, inspector variant) | always above the main window; slim title bar; non-modal |
| **Popover** | Small contextual tool (filters, sort) | anchored with a notch; closes on ESC or outside click |
| **Dialog (Alert)** | Destructive or confirm decisions | `NSAlert` style: icon + title + body + 1–3 buttons. Order: [Cancel] [Don't Save] [Save], with the default on the far right |
| **Full Screen** | Immersive work (log streaming) | menu bar auto-hides; ESC exits |

### 10.4 Minimum Window Size
- Recommended minimum for Apple Container Desktop: **1024×640pt** (sidebar + main + inspector all visible).
- With the sidebar collapsed, do not shrink below **720×480pt**.
- When the window narrows, toolbar items collapse into an "overflow" menu automatically (default `NSToolbar` behavior).

### 10.5 When to Use Sheet vs Dialog
- **Sheet**: a task that completes within the context of its parent window — saving a file, "run options" for a single container, a registry login form.
- **Dialog (Alert)**: an app-wide or irreversible decision — "Delete this container?", "Stop the service?". Destructive buttons get a red tint.
- Both are modal. Since modals steal focus, include only what can be read and decided within five seconds.

## 11. Liquid Glass — the Interface Layer

**Liquid Glass is a design language, not a background style.** On macOS 26 it is what the *interface layer* is made of — the bars, pills, panels, and controls that float above content. It behaves like a physical layer: it samples what is behind it, refracts it, and merges with neighbouring glass shapes. Everything under that layer — lists, log text, forms, the window itself — is **content**, and content stays opaque.

Two consequences carry the whole section:

- **Every translucent surface routes through `glassPanel` (§11.5).** That is what CLAUDE.md's "Liquid Glass is always on" rule means: it governs *how* a translucent surface is built, never *how many* surfaces are translucent.
- **Nothing on the content plane gets glass** (§11.6).

### House rules (normative)

1. **Glass is for the interface layer.** Floating chrome, bars, pills, cards that sit above content. Never the content itself, never a large background field. → §11.6
2. **Never stack glass on glass.** A glass shape inside another glass shape is a bug, not depth. → §11.2
3. **Glass shapes that read as one cluster must share a `GlassEffectContainer`.** Listed side by side without one, each shape samples and renders on its own, so they neither blend nor morph — the effect silently looks wrong rather than failing. → §11.8
4. **Nested rounded corners must be concentric**: inner radius = outer radius − the padding between them. `ConcentricRectangle` / `.rect(corners: .concentric)` computes it for you. → §11.9
5. **`.regular` is the default.** `.clear` only when content must show through strongly, and only with a readability layer behind the text. → §11.7
6. **Tappable glass gets `.interactive()`.** → §11.10
7. **`tint` carries meaning, not decoration.** It spends the accent budget defined in §2. → §11.10
8. **Accessibility is not optional**: Reduce Transparency → solid (§11.4); Reduce Motion → cross-fade instead of morphing (§21.4).

### 11.1 Material Types and Uses

| Material | Purpose | In Apple Container Desktop |
|---|---|---|
| **`sidebar`** | Left navigation panel | App sidebar (`NavigationSplitView`'s sidebar column — the material comes for free) |
| **`menu`** | Menu-bar menus, context menus | Overflow menu on container rows |
| **`popover`** | Floating controls bigger than tooltips, smaller than sheets | Filter popover, sort picker |
| **`HUD`** | Media controls, short status overlays | Log control pills (follow / pause) |
| **`titlebar / chrome`** | Unified toolbar background | Top toolbar |
| **`window background`** | Main window surface | Body container background |
| **`header / footer`** | Sticky list headers, status bars | Table headers, path bar |
| **`fullscreen UI`** | Translucent bottom bar in full-screen modals | Rarely used here |

System surfaces in this table (sidebar, toolbar, menu, sheet, popover) already render on their own material. Do not add `glassPanel` on top of them — that is rule 2.

### 11.2 Layering Rules

```
z-order (back → front)        material
────────────────────────────────────────────
Window background             .windowBackground     ← most opaque
Content area                  (solid or contentBackground)
Chrome (toolbar, header)      .titlebar / .headerView
Sidebar                       .sidebar              ← slightly translucent
Floating (popover, sheet)     .popover / .sheet     ← more translucent
HUD / overlay                 .hudWindow            ← most translucent
```

- **Stack at most two layers.** Glass-on-glass-on-glass destroys readability.
- **Glass inside glass is never the answer.** If two glass shapes have to coexist, they are either siblings in a `GlassEffectContainer` (§11.8) or one of them should be flat. Our system surfaces count as a layer: a `glassPanel` inside a `.sheet` or on the sidebar is already the second layer, so nothing further may be glass. `FormGroup` (`ServiceEditSheet.swift:619`) and `DaemonStatusPill` (`App.swift:219`) both sit at that limit — the controls inside them stay standard, non-glass controls.
- Each layer must visually separate from the one behind it. If it doesn't, bump the material one step "thicker" (`regularMaterial → thickMaterial`).
- **Never place text directly on a Glass background** — vibrancy pulls color from behind and unbalances contrast. Use the `labelColor` semantic token, and if contrast is borderline add a solid-fill ink layer underneath the text. `ContainerLogsView.swift:91` is the reference implementation: the log body is `Color(nsColor: .textBackgroundColor)`, not glass.

### 11.3 Light / Dark Mode
- Materials and semantic colors adapt to the system appearance on their own — no per-scheme override needed. Never hard-code hex.
- Manual overrides live only in the app's Settings → Appearance (Light / Dark / System), stored in `@AppStorage("apple-container-desktop-theme")` and applied once at the root with `.preferredColorScheme(_:)`.

### 11.4 Reduce Transparency (Accessibility)
- When System Settings → Accessibility → Display → "Reduce transparency" is on, **every material must fall back to a solid fill**.
- `glassPanel` reads the environment and branches — the fallback is centralized, so any new surface inherits it (the SDK branch is elided here; the full gate is in §11.5):

```swift
struct GlassPanel: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var cornerRadius: CGFloat = 12

    func body(content: Content) -> some View {
        if reduceTransparency {
            content.background(RoundedRectangle(cornerRadius: cornerRadius)
                .fill(Color(nsColor: .windowBackgroundColor)))
        } else {
            // macOS 26 SDK → .glassEffect(), otherwise → .ultraThinMaterial
        }
    }
}
```

- Any new glass API adopted later must branch the same way. Reduce Transparency does not mean "thinner glass"; it means **no glass**.

### 11.5 The `glassPanel` Modifier and the SDK Gate (`DesignSystem.swift`)

- Every panel, card, and HUD uses `.glassPanel(cornerRadius:)`. Do not scatter `.background(.ultraThinMaterial)` or hand-rolled opacity ad hoc — the Reduce Transparency fallback and the macOS 26 SDK gate live in one place.
- Sidebar, toolbar, and menu surfaces need no modifier at all: `NavigationSplitView`, `.toolbar`, `.contextMenu`, and `MenuBarExtra` already render on system materials.
- Modals need no portal workaround. `.sheet`, `.alert`, `.confirmationDialog`, and `.popover` are presented by the system outside the presenting view's hierarchy, so they are never clipped by a translucent parent (the web build's `createPortal` rule is gone).

**Three branches, in this order** (`GlassPanel.body`):

| Order | Condition | Result |
|---|---|---|
| 1 | `accessibilityReduceTransparency` | Solid `windowBackgroundColor` fill |
| 2 | `#if canImport(FoundationModels)` **and** `#available(macOS 26.0, *)` | Native `.glassEffect(in: .rect(cornerRadius:))` |
| 3 | otherwise | `.ultraThinMaterial` vibrancy |

**Why the gate is doubled.** `#available(macOS 26.0, *)` is a *runtime* check — it decides what happens on the user's machine, but the call still has to compile. `.glassEffect()` does not exist in SDKs older than macOS 26, so a build against an older SDK fails at compile time before `#available` ever matters. `#if canImport(FoundationModels)` decides the *SDK generation* at compile time (FoundationModels first appears in the macOS 26 SDK). Both are required: `#if` picks whether the code exists, `#available` picks whether it runs.

**Do not use `#if compiler(>=6.2)` for this.** The compiler version and the SDK version are independent — a swift.org toolchain paired with an older Xcode SDK reports a new compiler and has no `.glassEffect`, and the build breaks. CI (`.github/workflows/release-swift.yml`) emits a `::warning::` when the runner's SDK is below 26 and builds the vibrancy fallback instead.

**Gate pattern for higher-level glass APIs.** While the deployment target is macOS 15 (§11.13), anything above `glassEffect` — `GlassEffectContainer`, `glassEffectID`, `buttonStyle(.glass)`, `ConcentricRectangle`, `backgroundExtensionEffect`, `scrollEdgeEffectStyle` — needs the same double gate. Write it **once**, as a wrapper that degrades to a no-op, so call sites never fork:

```swift
/// Groups glass siblings so they blend and morph (§11.8).
/// Older SDK or older OS: returns the children unchanged — the panels keep their vibrancy fallback.
@ViewBuilder
func glassCluster<Content: View>(
    spacing: CGFloat = 8, @ViewBuilder content: () -> Content
) -> some View {
    #if canImport(FoundationModels)      // compile-time: macOS 26 SDK?
    if #available(macOS 26.0, *) {       // runtime: macOS 26 machine?
        GlassEffectContainer(spacing: spacing) { content() }
    } else {
        content()
    }
    #else
    content()
    #endif
}
```

The rule this encodes: **a gated wrapper must be transparent** — the fallback branch returns the same children, so the view tree does not split into two shapes that then drift apart. A glass feature that cannot degrade to a no-op does not belong in the app while the target is macOS 15; it belongs in the §11.13 decision instead.

### 11.6 Where Glass Goes — and Where It Must Not

| Glass (interface layer) | Never glass (content plane) |
|---|---|
| Floating toolbars and control pills (`ContainerLogsView.swift:131`) | Log output, terminal-like text, any monospaced stream |
| Status pills and overlays (`DaemonStatusPill`, `App.swift:219`) | Table/list row backgrounds — rows are content, selection is drawn by `List` |
| Grouped cards over a page background (`SectionCard`, `FormGroup`) | Text fields and editors (their own control background) |
| Sheet-level grouping panels | Large background fields and full-bleed brand surfaces (§22.5) |
| Menu / popover surfaces (system-provided) | Anything scrolling behind a long body of text |

Two tests before adding `glassPanel` to something:

1. **Does it float above content, or is it the content?** If scrolling moves it, it is probably content.
2. **Is there already a material behind it?** Sidebar, sheet, popover, and toolbar all count as one layer (§11.2).

**Worked example.** The pull-progress log in `ImagesView.swift` once put `glassPanel(cornerRadius: 6)` under scrolling monospaced text — the content plane, contradicting rule 1. It now uses the same shape as `ContainerLogsView.swift:91`: a solid `textBackgroundColor` ink layer under the text, with glass reserved for surfaces that float above content. Both log bodies are solid; neither is glass.

### 11.7 Glass Tiers: `.regular` / `.clear` / `.identity`

| Tier | When | Conditions |
|---|---|---|
| `.regular` | **Default.** Every panel, card, pill, and bar in this app | None — this is what `glassPanel` produces |
| `.clear` | Only when the content behind must stay strongly visible (media, a full-bleed image, a hero field) | Requires a readability layer: a dimming scrim or a solid ink layer behind the text (§11.2). Text-carrying UI on bare `.clear` fails §19.2 contrast |
| `.identity` | The "no effect" branch when a glass treatment is applied conditionally | Keeps the modifier chain uniform instead of forking the view tree |

We use `.regular` only (implicitly, via `glassEffect(in:)`). Introducing `.clear` requires the readability layer in the same commit — no exceptions, and the contrast has to be checked in both appearances.

### 11.8 `GlassEffectContainer` — When It Is Mandatory

Glass elements only blend, merge, and morph with each other when they are **inside the same `GlassEffectContainer`**. Placed side by side without one, each shape samples the background independently, so adjacent pills stay visibly separate and any transition between them cross-dissolves instead of morphing. This is the failure mode that looks "almost right" — nothing errors, the effect is simply not there.

**Rule:** glass shapes that read as **one cluster** — same row, one padding step apart, or animating between each other — share one container. Cards separated by section headers and full page spacing are independent surfaces and do not need one.

Where this lands in our app today:

| Site | Status | Verdict |
|---|---|---|
| Log toolbar, `ContainerLogsView.swift:131` | One `glassPanel` around plain controls | **Fine as is.** The moment those buttons become `.buttonStyle(.glass)`, drop the outer panel and wrap the row in a container — otherwise it is glass-on-glass (§11.2) *and* an uncontained cluster |
| `DaemonStatusPill`, `App.swift:219` | Single pill in `.safeAreaInset(edge: .bottom)` | Same conditional: one shape today, container required if it ever splits into pill + separate glass action button |
| `FormGroup` × 4, `ServiceEditSheet.swift:619` | **Adopted** — wrapped in `glassCluster(spacing: 16)` (`ServiceEditSheet.swift:128`) | They read as one stack of grouped fields, so the container is what makes them behave as one glass surface. The only container in the app |
| `SectionCard` stacks (`ContainerInspectView`, `SettingsView`, `ProjectDetailView`) | Multiple sibling panels per page | Independent cards, separated by headers and 20pt page margins — a container is optional and low-value here |

Adopting a container is gated work: use the `glassCluster` wrapper from §11.5 (implemented in `DesignSystem.swift:64` — note it is `@MainActor`, since `GlassEffectContainer.init` is), never an inline `#if` at the call site.

### 11.9 Concentric Corners

A rounded shape nested inside another rounded shape must be **concentric** — the curves have to stay parallel, which means:

```
inner radius = outer radius − padding between them     (floor at 0)
```

Get this wrong and the corners visibly pinch or bulge. `ConcentricRectangle()` and `.glassEffect(in: .rect(corners: .concentric))` compute it from the container shape, and `.containerShape(.rect(cornerRadius:))` is how a parent declares that shape to its children.

Current geometry — every panel's padding is already ≥ its radius, so each inner radius floors at 0, and nothing is mis-nested today:

| Panel | Outer radius | Padding | Correct inner radius |
|---|---|---|---|
| `SectionCard` (`DesignSystem.swift:155`) | 12 | rows have no inset shape | n/a |
| Log toolbar (`ContainerLogsView.swift:191`) | 8 | 8 | 0 (square) |
| `FormGroup` (`ServiceEditSheet.swift:638`) | 8 | 10 | 0 (square) |
| `DaemonStatusPill` (`App.swift:260`) | 8 | 10 | 0 (square) |
| Pull log (`ImagesView.swift`) | — (solid ink layer, not glass) | 8 | — |

The rule starts to bite the moment a panel radius exceeds its padding — a 16pt card with 8pt padding needs 8pt inner corners. At that point use `ConcentricRectangle` rather than a hand-computed literal, so the two stay in sync when the padding changes.

### 11.10 `.interactive()` and `tint`

- **`.interactive()`** — a glass shape that is itself tappable must respond to touch/press; a static panel must not. Today no glass shape in this app is the tap target (panels are containers; the buttons inside them are standard controls), so this does not apply yet. Any future glass button or tappable pill gets `.interactive()` in the same commit that makes it tappable.
- **`tint`** — spends the accent budget from §2, which allows exactly one chromatic accent. Tint a glass surface only to carry **meaning** (a destructive context, a primary action), never to decorate or to brand a panel. State that is already communicated by a `StatusBadge` (symbol + color + VoiceOver label) must not be repeated as a tint on the glass behind it — that is decoration.
- Because tint is chromatic, it is subject to §19.1 "Differentiate Without Color": a tint may reinforce meaning, never be the only signal for it.

### 11.11 Edge Effects: `backgroundExtensionEffect` and `scrollEdgeEffect*`

Both address the same seam: **content meeting chrome**.

- **`.backgroundExtensionEffect()`** continues a view's own background underneath adjacent chrome (sidebar, toolbar), so a full-bleed field does not stop at a hard edge. We have no full-bleed imagery today; the only plausible candidate is the onboarding hero field (§22.5). Not adopted.
- **`.scrollEdgeEffectStyle(.soft, for: .all)` / `.scrollEdgeEffectHidden(true, for: .all)`** control how scrolling content fades where it passes under a bar. Candidates here are the scroll views that run under the unified toolbar / `PageHeader`: `ContainerInspectView` tab content, `SettingsView`, and the log body under the floating toolbar in `ContainerLogsView`. `.scrollEdgeEffectHidden` is the escape hatch for a surface where the fade fights the content — a monospaced log is the likely case. Not adopted; if adopted, one decision for all pages, not per-screen taste.

### 11.12 Current Adoption (status, not roadmap)

Verified against the source. This table records **where we actually are**, so the gap between "Liquid Glass as a material" and "Liquid Glass as a design language" is visible at a glance.

| API | Used? | Where / why not |
|---|---|---|
| `.glassEffect(in: .rect(cornerRadius:))` | **Yes** | `GlassPanel`, `DesignSystem.swift:42` — the only call site |
| `.glassPanel(cornerRadius:)` | **Yes** | 5 call sites: `App.swift` (daemon pill), `ProjectsView` / `ContainerLogsView` / `ServiceEditSheet` (floating panels), `DesignSystem` (`SectionCard` — every page-level card reaches glass through this one) |
| `.ultraThinMaterial` fallback | **Yes** | Same modifier, pre-26 SDK / pre-26 OS branch |
| Reduce Transparency solid fallback | **Yes** | Same modifier, first branch |
| `GlassEffectContainer` | **Yes** | One site: the four `FormGroup` panels in `ServiceEditSheet`, via the `glassCluster` gated wrapper (`DesignSystem.swift:64`). Remaining candidates in §11.8 |
| `.glassEffectID(_:in:)` / `.glassEffectUnion(id:namespace:)` | No | No morphing UI yet |
| `.glassEffectTransition(.matchedGeometry)` | No | See §21.4 |
| `.glassEffect(.regular.interactive())` | No | No glass shape is a tap target (§11.10) |
| `.glassEffect(.clear)` / `.tint(_:)` | No | §11.7 / §11.10 |
| `.buttonStyle(.glass)` / `.glassProminent` | No | All buttons are standard `.borderless` / `.bordered` |
| `ConcentricRectangle` / `.rect(corners: .concentric)` | No | Every inner radius currently floors at 0 (§11.9) |
| `.backgroundExtensionEffect()` | No | No full-bleed surface (§11.11) |
| `.scrollEdgeEffectStyle` / `.scrollEdgeEffectHidden` | No | §11.11 |
| `NSGlassEffectView` (AppKit) | No | No AppKit-hosted glass surface |

**Summary: Liquid Glass is adopted as a translucent background material and nothing else.** The clustering, morphing, concentric-corner, and edge-effect parts of the language are unused. That is a recorded state, not a backlog — anything from the "No" column is adopted deliberately, with its gate (§11.5) and its accessibility fallback (§11.4, §21.4) in the same change.

### 11.13 Open Decision: Deployment Target

**Undecided. Do not change unilaterally.** Current state: `Package.swift` declares `swift-tools-version: 6.0` and `platforms: [.macOS(.v15)]`.

| Option | Gains | Costs |
|---|---|---|
| **Stay on `.macOS(.v15)`** (current) | Keeps every macOS 15 user | Each higher-level glass API needs the double gate from §11.5, and a fallback branch that must stay visually coherent |
| **Move to `.macOS(.v26)`** | The full design language with no gates; one view tree | Requires `swift-tools-version: 6.2` or newer (`.v26` is rejected under 6.0), and drops macOS 15 users |

Context for whoever decides: Apple Container itself runs on macOS 15+, while its networking features need macOS 26 — so the runtime floor is already split, and part of the app's own feature set is 26-only.

**Working assumption until decided: stay on v15**, and keep every gate inside the single wrapper pattern in §11.5 so the decision stays a one-file change.

## 12. Sidebar & Source List

The heart of navigation. The left sidebar in Apple Container Desktop groups Containers / Images / Volumes / Networks / Environment / Settings.

### 12.1 Spec

| Property | Value |
|---|---|
| Width | 220pt default, 180pt min, 320pt max (user-draggable) |
| Material | `sidebar` vibrancy / Liquid Glass |
| Section header | SF Pro Text 11pt semibold, uppercase, letter-spacing 0.05em, `secondaryLabelColor` |
| Section header padding | top 12pt, bottom 4pt, inline 12pt |
| Item height | 28pt (comfortable), 24pt (compact) |
| Item padding | inline 10pt, 8pt gap between icon and label |
| Icon | SF Symbol 16pt (regular scale, medium weight) |
| Label | SF Pro Text 13pt regular, `labelColor` |
| Selected state | `controlAccentColor` background + white text, 8pt radius; full opacity when the window is key, 50% dim when inactive |
| Hover | `rgba(0,0,0,0.06)` (light) / `rgba(255,255,255,0.06)` (dark), weaker than selection |
| Indentation | 16pt per level; disclosure triangle sits 4pt to the left of the label |
| Badge (count) | Right-aligned, 13pt text, pill (radius 8pt), background 15% of `tertiaryLabelColor` |

### 12.2 Source List Idioms
- **Grouping**: uppercase section titles such as "TRACKING" / "LIBRARY" / "DEVICES".
- **Disclosure**: collapsible groups reveal a ▶︎ triangle only on hover.
- **Drag**: reorder via drag; show a 2pt accent-colored drop indicator.
- **Context menu**: right-click → "Rename / Duplicate / Delete" (§14).
- **Selection**: single-select by default. Multi-select with ⌘-click / ⇧-click.

### 12.3 Sidebar Collapse
- Provide a **sidebar-toggle** button in the toolbar (SF Symbol `sidebar.leading`).
- The sidebar auto-collapses below `960pt` window width (system default). Once the user explicitly expands it, do not auto-collapse again.

## 13. Toolbar Integration

### 13.1 Spec

| Property | Value |
|---|---|
| Height | 52pt (standard), 38pt (compact, user setting) |
| Icon size | SF Symbol 17pt (body + small scale) |
| Item spacing | 4pt (adjacent buttons) — 12pt (between groups) |
| Item height | 28pt (button hit area) |
| Button corner | 7pt (continuous); hover background 6% of `controlBackgroundColor` |
| Search field | 28pt height, 7pt corner, `NSSearchToolbarItem` equivalent (expands on click) |
| Title / context | Current selection name in the left or center (SF Pro Display 15pt semibold) |

### 13.2 Placement Rules
- **Left**: app-level navigation (sidebar toggle, back/forward).
- **Center**: the current context's title, or a segmented control (e.g., `List | Grid`).
- **Right**: contextual actions (+ create, search, share). Help/settings live at the far end.
- **Never** place destructive or rare actions ("Delete all") in the toolbar. Use the context menu or overflow.

### 13.3 Toolbar Customization
- Users open the customization sheet with `⌘`-click (native behavior).
- The palette exposes every available item plus the three display modes (Icon Only / Text Only / Icon and Text) and a size toggle (Small / Regular).

### 13.4 Search Field
- Use an `NSSearchToolbarItem`-equivalent component with the SF Symbol `magnifyingglass`, placeholder "Search", and `⌘F` to focus.
- During search, show an "x" clear button on the right.
- Scope tokens sit to the left of the field, or below it as a segmented control.

## 14. Menus & Context Menus

### 14.1 Menu Bar (System Menus)
The top-of-screen menu bar orders: Apple menu → App menu → standard menus (File, Edit, View, Window, Help). Recommended structure for this app:

```
  Container                    File                 Edit               View                    Containers        Window         Help
  ─────────                    ────                 ────               ────                    ──────────        ──────         ────
  About Apple Container        New Container…  ⌘N   Undo        ⌘Z    Show Sidebar       ⌘⌥S  Start             Minimize  ⌘M   Help
  Check for Updates…           New Project…   ⇧⌘N   Redo      ⇧⌘Z    Hide Sidebar       ⌘⌥S  Stop              Zoom            What's New
  Settings…               ⌘,   Open Dockerfile ⌘O                     Enter Full Screen ⌃⌘F   Restart                            Release Notes
  ─                            Import…                    Cut        ⌘X  Show Inspector    ⌘I  ─                 Bring All to Front
  Services                ▶    Export Logs…             Copy        ⌘C  Compact Toolbar       Delete…        ⌘⌫   ─
  Hide Apple Container    ⌘H   ─                        Paste       ⌘V  ─                     ─                 Containers  ✓
  Hide Others            ⌥⌘H   Close Window   ⌘W        Select All  ⌘A  Refresh            ⌘R  Inspect
  Show All                     Quit            ⌘Q        Find…       ⌘F  Zoom In         ⌘+    Copy Command
  ─                                                     Find Next  ⌘G                          Copy ID    ⇧⌘C
  Quit Apple Container    ⌘Q
```

- Every feature is reachable from the menu bar. Toolbar and context menus are **shortcuts**, not the sole entry point.
- Keyboard shortcuts: respect the system standards (⌘N new, ⌘W close, ⌘Q quit, ⌘, settings). Pick custom shortcuts that don't collide.
- Disabled items dim to 40% label color. Keep them visible and in order; never hide or reorder.

### 14.2 Context Menus
- Right-click / Control-click / two-finger tap / keyboard menu key.
- **Only directly-relevant actions** — something like "Start / Stop / Restart / Inspect / Copy ID / Copy Command / Delete…".
- Destructive actions go below a separator and get a red tint.
- Avoid nesting beyond one submenu level.

### 14.3 Pull-down / Pop-up Buttons
- Use them for toolbar overflow and single-field selectors.
- Show the current value inside the button with a `chevron.down` glyph on the right.

## 15. Controls (Buttons, Segments, Switches, Steppers, Fields)

HIG combines controls along two axes: **size** (Mini / Small / Regular / Large) and **style** (Bordered / Borderless / Plain / Pill).

### 15.1 Button

| Size | Height | Font | Padding | Radius |
|---|---|---|---|---|
| Mini | 20pt | 10pt | 6pt × 2pt | 5pt |
| Small | 24pt | 11pt | 8pt × 3pt | 6pt |
| **Regular (default)** | **28pt** | **13pt** | **12pt × 4pt** | **7pt** |
| Large | 38pt | 15pt | 18pt × 7pt | 8pt |

**Styles**
- **Bordered (default)**: `controlBackgroundColor` + 1pt `separatorColor` border. The staple style for toolbars and forms.
- **Default (primary)**: `controlAccentColor` background + white text. The default button in a dialog also pulses — activated by `⏎`.
- **Destructive**: red tint (`.tint(.red)` or `systemRed`).
- **Borderless / Plain**: acts like a text link. Secondary toolbar actions, inline card CTAs.
- **Pill (marketing)**: 980pt radius — reserved for brand hero modules.

**Keyboard**: the default button responds to `Return` / `Enter`; cancel responds to `Escape`. A pulsing blue glow on the default button is system-provided.

### 15.2 Segmented Control
- 28pt tall (Regular), 7pt corner.
- The active segment uses `controlAccentColor` with white text; the rest use `labelColor`.
- In toolbars, use for List/Grid switches, sort-by pickers, etc.

### 15.3 Switch (on/off)
- Same pill shape as iOS. 16pt tall, 26pt wide.
- On: `controlAccentColor`. Off: `quaternaryLabelColor`.
- Use **only for settings that apply immediately**. If a form needs to be submitted, use a Checkbox instead.

### 15.4 Checkbox & Radio
- Square 14pt (checkbox), circle 14pt (radio).
- Label is on the right, 16pt gap, 13pt regular.
- Checked state: `controlAccentColor` + white checkmark (SF Symbol `checkmark`).

### 15.5 Stepper
- Two 16pt-wide buttons (up/down or −/+) with a number field beside or between them.
- Arrow keys `↑` / `↓` increment/decrement.

### 15.6 Text Field

| Property | Value |
|---|---|
| Height | 22pt (inline) / 28pt (form) |
| Font | SF Pro Text 13pt |
| Padding | inline 8pt, vertical 4pt |
| Corner | 6pt |
| Border | 1pt `separatorColor` (focus: 2pt `controlAccentColor`) |
| Placeholder | `placeholderTextColor` (close to `tertiaryLabelColor`) |

### 15.7 Progress & Spinner
- **Determinate progress**: thin horizontal bar, 4pt tall, `controlAccentColor`.
- **Indeterminate spinner**: equivalent to `NSProgressIndicator`. For short tasks use the spinner; for long ones use a progress bar.
- Long-running operations (logs, pull, build) show %, ETA, and a Cancel button.

### 15.8 Tooltip
- Appears after 500ms hover. 11pt caption, positioned below the target, `windowBackgroundColor` background with a 1pt border and 4pt radius.
- **Mandatory** on icon-only buttons.

## 16. SF Symbols & Iconography

### 16.1 Principles
- Prefer system symbols (6,000+). Draw custom icons only when no symbol fits.
- Symbols expose **variable weight / scale / variant (fill, slash, circle)**. Match symbol weight to surrounding text weight (Regular text → Regular symbol).
- Render modes: `monochrome` (default), `hierarchical` (three tones of one color), `palette` (two colors), `multicolor` (system-defined).

### 16.2 Sizes
| Context | SF Symbol size |
|---|---|
| Toolbar icon | 17pt (body + small scale) |
| Sidebar icon | 16pt |
| Inline (next to body) | 13pt |
| Empty-state illustration | 56–96pt, hierarchical or multicolor |

### 16.3 Project Symbol Vocabulary

| Use | SF Symbol |
|---|---|
| Containers | `shippingbox` |
| Running | `play.circle.fill` (green tint) |
| Stopped | `stop.circle` (gray) |
| Paused | `pause.circle` (yellow tint) |
| Images | `square.stack.3d.down.right` |
| Volumes | `externaldrive` |
| Networks | `network` |
| Environment | `key` |
| Logs | `text.alignleft` |
| Terminal | `terminal` |
| Settings | `gearshape` |
| Sidebar toggle | `sidebar.leading` |
| Inspector toggle | `sidebar.trailing` |
| Search | `magnifyingglass` |
| Delete | `trash` (red tint when destructive) |
| Start / Stop | `play.fill` / `stop.fill` |

## 17. Pointer & Keyboard

### 17.1 Pointer States
- **Arrow** (`NSCursor.arrow`): general content.
- **I-beam** (`.iBeam`): editable text.
- **Pointing Hand** (`.pointingHand`): links and clickable icons.
- **Resize** (`.resizeLeftRight`, `.resizeUpDown`): dividers and window corners.
- **Open/Closed Hand** (`.openHand` / `.closedHand`): draggable objects.
- **Not Allowed** (`.operationNotAllowed`): drop not permitted.

Standard controls set these themselves. Reach for `.onContinuousHover` + `NSCursor.push()`/`pop()` only on custom hit areas.

### 17.2 Hover Feedback
- Buttons darken by 6% on light / lighten by 6% on dark on hover.
- Links gain an underline on hover.
- List/table rows gain an `rgba(0,0,0,0.04)` / `rgba(255,255,255,0.04)` background on hover.
- **Hover transitions must be ≤ 120ms** with no delay.

### 17.3 Keyboard Shortcuts (this app)

| Action | Shortcut |
|---|---|
| New container | ⌘N |
| New project | ⇧⌘N |
| Open Dockerfile | ⌘O |
| Toggle sidebar | ⌘⌥S |
| Toggle inspector | ⌘I |
| Enter full screen | ⌃⌘F |
| Search | ⌘F |
| Find next | ⌘G |
| Refresh | ⌘R |
| Delete selection | ⌘⌫ |
| Inspect selection | ⌘↵ |
| Copy ID | ⇧⌘C |
| Copy command | ⌥⌘C |
| Settings | ⌘, |
| Close window | ⌘W |
| Quit | ⌘Q |

### 17.4 Full Keyboard Access (Tab navigation)
- When `⌃F7` (or System Settings → Keyboard → "All controls") is on, Tab must iterate every control.
- **Focus order matches visual order.** Declare views in reading order so the focus chain follows it; reorder with `.focusSection()` only when the layout demands it.
- The focus ring is system-default (2pt `controlAccentColor` + 3pt halo) and comes free with standard controls. A custom hit area must opt in with `.focusable()` and let the system draw the ring — never suppress it.

### 17.5 Escape / Return
- `Escape`: close modals, sheets, popovers; clear search.
- `Return`: activate the form's default button.
- `Space`: toggle checkboxes; preview the selected file/cell (Quick Look-like).

## 18. Layout (macOS native)

### 18.1 Margins
- **Window content insets**: 16pt top/bottom, 20pt left/right (standard). Inspector internals use 12pt.
- **Vertical gap between sections**: 24pt default, 32pt around groups.
- **Label + control gap**: 8pt horizontal, 6pt vertical.

### 18.2 Reading Order
- Left-to-right, top-to-bottom. The view hierarchy must be declared in the same order so the VoiceOver rotor follows the same path.
- Mirror the layout for RTL languages.

### 18.3 Safe Area
- With `.windowStyle(.hiddenTitleBar)`, content runs under the title-bar strip: keep the top ~28pt free of interactive controls, and the leading 78pt clear of the traffic lights (§10.1).
- Attach a bottom status bar with `.safeAreaInset(edge: .bottom)` — it reserves the space instead of overlapping the scroll content (see the daemon status pill in `App.swift`).

### 18.4 Dynamic Type (macOS)
macOS body text is **smaller** than iOS (iOS 17pt vs macOS 13pt). Use this scale.

| Style | Font | Size | Weight | Line Height |
|---|---|---|---|---|
| Large Title | SF Pro Display | 26pt | 600 | 32pt |
| Title 1 | SF Pro Display | 22pt | 600 | 26pt |
| Title 2 | SF Pro Display | 17pt | 600 | 22pt |
| Title 3 | SF Pro Display | 15pt | 600 | 20pt |
| Headline | SF Pro Text | 13pt | 600 | 16pt |
| Body | SF Pro Text | 13pt | 400 | 16pt |
| Callout | SF Pro Text | 12pt | 400 | 15pt |
| Subheadline | SF Pro Text | 11pt | 400 | 14pt |
| Footnote | SF Pro Text | 10pt | 400 | 13pt |
| Caption 1 | SF Pro Text | 10pt | 400 | 13pt |
| Caption 2 | SF Pro Text | 10pt | 300 | 13pt |

- Apply negative letter-spacing at every size (§3 principle).
- This scale is fixed in code as the `Font.hig*` constants in `DesignSystem.swift` (`.higBody`, `.higTitle1`, `.higSectionHeader`, …). Use those instead of writing `Font.system(size:)` inline.

## 19. Accessibility

### 19.1 System Setting Support

| Setting | Response |
|---|---|
| **Reduce Transparency** | Glass → solid fallback (§11.4) |
| **Reduce Motion** | Slide/parallax → cross-fade; animations ≤ 100ms or disabled |
| **Increase Contrast** | 2pt borders, 7:1 text contrast, tint saturation +10% |
| **Differentiate Without Color** | Convey state with icons/text, not color alone (running isn't just a green dot — it also shows `play.fill`) |
| **VoiceOver** | Every image/icon button carries `.accessibilityLabel(_:)`, plus a value or state where it has one |
| **Full Keyboard Access** | Every control is Tab-reachable with a visible focus ring |

Each of these is an environment read, so a view can branch on it the way `GlassPanel` does (§11.4):

```swift
@Environment(\.accessibilityReduceTransparency) private var reduceTransparency
@Environment(\.accessibilityReduceMotion) private var reduceMotion
@Environment(\.colorSchemeContrast) private var contrast   // .increased when "Increase Contrast" is on
@Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
```

### 19.2 Contrast
- Normal text ≥ **4.5:1**, large text (17pt+ bold / 22pt+) ≥ **3:1**.
- Disabled text ≥ 2.5:1 (if below that threshold, pair the state with an icon).
- **Always audit contrast on Glass** — vibrancy may pull the ratio under 4.5:1. Fix by thickening the material (`thickMaterial`) or adding a solid ink layer behind the text.

### 19.3 Target Size
- **macOS is pointer-driven; 22×22pt is the minimum hit area.**
- Frequent/toggle/live actions (e.g., Play/Stop pill): 28pt.
- Icon-only toolbar buttons: visual 17pt symbol inside a 28pt+ hit area.

### 19.4 Focus Indicator
- **Never suppress keyboard focus.** The system ring is 2pt `controlAccentColor` + a 3pt halo; standard controls draw it for free.
- A custom hit area (a tappable row, a bare `Image` used as a button) must become a real `Button` or opt in with `.focusable()` so it gets the same ring. Don't paint a substitute.
- The ring must remain distinguishable from sidebar/list selection.

### 19.5 VoiceOver
- Icon-only buttons: `.accessibilityLabel(_:)` is required — the `.help(_:)` tooltip does not replace it.
- Dynamic state changes (e.g., "Started successfully"): post an accessibility announcement, or surface the result in an `.alert` the user cannot miss.
- Modals and sheets: `.sheet` / `.alert` / `.confirmationDialog` already announce themselves as dialogs and trap focus. Don't rebuild one from a `ZStack` overlay — that loses both.
- List rows: a `List(selection:)` row is already an accessible, selectable element. Add `.accessibilityLabel`/`.accessibilityValue` only when the visible text alone is ambiguous.

## 20. System Integration

### 20.1 Menu Bar Extra (Status Item)
- A persistent icon in the top-right menu bar. Shows app state (container service running/stopped), quick actions (Start/Stop), a recent-containers list.
- Uses the SF Symbol `shippingbox` as a template image (no color — the system renders it monochrome).
- Even when the window is closed, the menu bar extra still exposes the primary actions.

### 20.2 Dock Icon
- Badge (number): count of running containers. Display is user-controlled.
- Bounce: once, only on fatal errors.
- Context menu (right-click the dock icon): "Start All / Stop All / New Container / Quit".

### 20.3 Notifications
- **Not implemented.** Today, results surface in-window (`.alert`) and in the menu bar extra; nothing is posted to Notification Center.
- If added, use the `UserNotifications` framework for container start/fail/exit events.
- **Silent by default.** Enable sound only if the user opts in.
- Reserve urgency for the rare informational-vs-urgent split. Do not spam.

### 20.4 Quick Look / Share / Services
- Make log files, image manifests, etc. previewable via Quick Look.
- In the share menu (`NSSharingService`), expose container ID, command, and log files.

### 20.5 Handoff / Universal Clipboard / iCloud
- Consider iCloud sync for project settings and env-var profiles (exclude secrets).
- Command copy must work with Universal Clipboard across Apple devices (standard pasteboard).

### 20.6 Updates
- **There is no auto-updater.** Each release ships a DMG (`scripts/make-dmg.sh`) from the GitHub release; the bundle is ad-hoc signed, so `install.sh` strips the quarantine attribute. Updating is a manual reinstall.
- Consequently, no UI may promise an update check. If an in-app updater is ever added, "Check for Updates…" belongs under the App menu with release notes in a dialog — the §14.1 menu sketch keeps that slot reserved.

## 21. Animation & Motion

### 21.1 Principles
- **Motion with purpose.** Motion explains space and relationship ("this sheet came out of that button") or provides feedback.
- **Fast and restrained.** Most durations land between 150–250ms with ease-out.
- **Respect Reduce Motion**: swap to cross-fade immediately.

### 21.2 Standard Timings
| Purpose | Duration | Easing |
|---|---|---|
| Hover feedback | 80–120ms | ease-out |
| Sidebar collapse/expand | 200ms | ease-in-out |
| Sheet slide | 300ms | `cubic-bezier(0.32, 0.72, 0, 1)` (springy ease-out) |
| Popover scale-in | 180ms | ease-out |
| Page transition | 220ms | ease-in-out |

### 21.3 Forbidden
- Bouncing more than once.
- Parallax (without respecting Reduce Motion).
- Looping decorative animations (spinners aside).

### 21.4 Glass Morphing (§11.8)

- Glass shapes only morph into one another inside a shared `GlassEffectContainer`, matched by `.glassEffectID(_:in:)` and driven by `.glassEffectTransition(.matchedGeometry)`. Without the container there is no morph — the shapes cross-dissolve, and the animation silently reads as a plain fade.
- **Morphing is for identity, not for arrival.** Use it when one glass shape *becomes* another (a pill expanding into a panel, two controls merging). A panel simply appearing uses the standard 180–220ms fade from §21.2.
- **Reduce Motion turns morphing off**: fall back to a cross-fade at the §21.2 timings. Read `@Environment(\.accessibilityReduceMotion)` and branch — a morph is a position-and-shape animation, exactly what the setting exists to suppress.
- Under the macOS 15 deployment target these APIs need the double gate from §11.5, and the fallback branch must animate acceptably on its own. None of this is adopted today (§11.12).

---

# Part III. Apple Container Desktop Conventions

This section turns the rules above into concrete decisions about the app's real screens.

## 22. Screen-by-Screen Mapping

### 22.1 Global Chrome
- **Title bar**: unified with toolbar via `.windowStyle(.hiddenTitleBar)`.
- **Sidebar**: `NavigationSplitView`'s sidebar column (180 / 220 / 320pt), with sections `Workspace / Objects / System`.
  - Workspace: Projects, Environment
  - Objects: Containers, Images, Volumes, Networks
  - System: Settings, Domains, Registries
- **Toolbar**: [sidebar toggle] ···· current section title ···· [+ Create] [Search (⌘F)] [Inspector toggle].
- **Status bar (bottom, optional)**: container service status, builder status, version.

### 22.2 Containers List
- Pick "Containers" in the sidebar.
- Toolbar center: segmented `All | Running | Stopped`.
- Body: table or card view. Each row: status dot + SF Symbol, name, image, ports, CPU/MEM meter, creation time, overflow "⋯" (same items as the context menu).
- On selection, the right-side Inspector shows tabs (Overview / Logs / Env / Networks / Files / Stats).
- Right-click menu: Start / Stop / Restart / Inspect / Copy ID / Copy Command / Delete….
- Delete is a destructive alert (`⌘⌫` or menu).

### 22.3 Container Inspect
- Header: image thumbnail (placeholder SF Symbol) + name (inline rename, ⌘Return) + status pill.
- Tabs, each as a form or scrollable content.
- Secret values mask by default; an eye toggle reveals them.

### 22.4 Logs
- Monospaced font (SF Mono 12pt).
- Levels (INFO/WARN/ERROR/DEBUG) render as a colored prefix pill **and** a leading letter — "Differentiate Without Color" compliance.
- HUD-material pill on the top right: `Follow | Pause | Clear | Level filter | Search`.

### 22.5 Onboarding / Welcome
- **Brand aesthetic allowed** — 56px Display Hero headline, generous whitespace, two pill CTAs ("Learn more" / "Get Started").
- Background: `#f5f5f7` (or pure Apple black for the dark theme). The window itself still sits inside the Liquid Glass system.

### 22.6 Alert / Sheet
- Destructive: "Delete this container? This action cannot be undone." → [Cancel] [Delete (red)].
- Login: registry login sheet — title + fields + [Cancel] [Sign In].

## 23. Decision Checklist (Brand vs HIG)

For every new screen or component, walk this list in order:

1. **Is this everyday chrome/control?** → **HIG first** (Part II).
2. **Is this a rare "hero moment"?** (About, Welcome, empty-state hero, Release notes) → **Brand aesthetic allowed** (Part I); chrome still follows HIG.
3. **Text size**: body forms/lists 13pt / brand hero 56·40·28·21px.
4. **Color**: chrome uses semantic tokens (`labelColor`, `controlAccentColor`) / brand hero uses `#1d1d1f`, `#f5f5f7`, `#0071e3`.
5. **Radius**: controls 5–8pt / pill CTA (brand) 980px. **Nothing else.**
6. **Depth**: Glass (≤ 2 layers) or flat. Drop shadow is acceptable only for lifted cards in a single case.
7. **Does the screen still work with Reduce Transparency / Motion / Contrast all enabled?**
8. **Can every feature be reached with the keyboard alone?**
9. **Does VoiceOver read anything confusingly?**
10. **Liquid Glass stays on for the interface layer** — every translucent surface goes through `glassPanel` (CLAUDE.md hard rule), and nothing on the content plane is glass (§11.6).

---

# Part IV. Agent Prompt Guide (updated)

## 24. Quick Reference

### Color
- Accent / CTA / focus: `#0071e3` (light) · `#2997ff` (link on dark).
- Body text: `labelColor` semantic (fallback `#1d1d1f` / `#ffffff`).
- Secondary text: `secondaryLabelColor` (fallback `rgba(0,0,0,0.8)` / `rgba(255,255,255,0.72)`).
- Window background: `windowBackgroundColor` (fallback `#f5f5f7` / `#1d1d1f`).
- Separator: `separatorColor` (fallback `rgba(0,0,0,0.12)` / `rgba(255,255,255,0.15)`).
- Card shadow (brand only): `rgba(0,0,0,0.22) 3px 5px 30px 0px`.

### Radius
- Controls 5–8pt / search+filter 11pt / panel 12pt / pill (brand) 980px.

### Typography Selection
- 20pt+ → SF Pro Display / 19pt and below → SF Pro Text.
- Native chrome: §18.4 scale. Marketing hero: §3 scale.

## 25. Sample Prompts (in this project's context)

- "Build the sidebar as a `NavigationSplitView` column at `min: 180, ideal: 220, max: 320` — the sidebar material comes with it, so no `glassPanel`. Section headers 11pt uppercase semibold (`.higSectionHeader`) in `.secondary`, items 28pt tall / 13pt regular (`.higBody`), `Label` + SF Symbol at 16pt, count via `.badge(_:)`. Selection is `List(selection:)` — don't hand-roll the accent highlight."

- "Build the unified toolbar: 52pt tall, Liquid Glass material. Left: sidebar toggle (SF Symbol `sidebar.leading`). Center: current section title in SF Pro Display 15pt semibold. Right: [+ Create] [28pt search field, 7pt corner] [Inspector toggle]. Icon buttons use a 28pt hit area with a 17pt symbol. Tooltips everywhere."

- "Build the container-delete confirm alert as an `NSAlert` equivalent: icon left, title 'Delete this container?' 13pt semibold, body 'This action cannot be undone.' 13pt regular, buttons [Cancel (default Esc)] [Delete (red destructive, default Return)]. Sheet slides from the parent's title bar in 300ms with a springy ease-out; falls back to cross-fade under Reduce Motion."

- "Build an onboarding hero: 56px SF Pro Display weight 600 line-height 1.07 headline + 21px subtitle + [Learn More (outline pill)] [Get Started (Apple Blue filled pill)]. Background `#f5f5f7` (dark theme → pure black). The chrome keeps its existing Liquid Glass."

- "Context menu for a container row: menu material, items Start / Stop / Restart / ──── / Inspect / Copy ID / Copy Command / ──── / Delete… (red destructive). Keyboard shortcuts right-aligned. Disabled items at 40% dim."

## 26. Iteration Rules (updated)

1. Every interactive element uses `controlAccentColor` (`#0071e3`). No other accent colors.
2. Chrome uses the HIG scale (§18.4); hero moments use the brand scale (§3). Don't mix them.
3. Apply negative letter-spacing everywhere. SF Pro is engineered tight.
4. Keep shadows rare and soft. The default way to signal depth is "Glass + color contrast."
5. Liquid Glass stays on **all the time** for floating interface surfaces — routed through `glassPanel`, never hand-rolled, never on the content plane (§11.6), never glass on glass (§11.2). The Reduce Transparency fallback is mandatory.
6. Don't encroach on the traffic-light zone (the top-left 78pt strip).
7. Every feature must be reachable via the menu bar (§14.1) + its keyboard shortcut (§17.3) + toolbar/context — **at least two of those three**.
8. QA at least once with Reduce Motion + Increase Contrast + Differentiate Without Color all enabled.
9. Modals / sheets / popovers use `.sheet` / `.alert` / `.confirmationDialog` / `.popover` — the system presents them outside the view hierarchy, so nothing clips them and dialog semantics come free. Never rebuild one as a `ZStack` overlay.
10. Destructive actions always confirm and tint red. **Never the primary toolbar slot.**
