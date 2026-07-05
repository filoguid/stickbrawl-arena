# Technical Preferences

<!-- Populated by /setup-engine. Updated as the user makes decisions throughout development. -->
<!-- All agents reference this file for project-specific standards and conventions. -->

## Engine & Language

- **Engine**: Godot 4.6
- **Language**: GDScript
- **Rendering**: Forward+ (default Godot 4.x); 2D rendering pipeline
- **Physics**: Godot 2D Physics (`RigidBody2D`, `CharacterBody2D`)

## Input & Platform

<!-- Written by /setup-engine. Read by /ux-design, /ux-review, /test-setup, /team-ui, and /dev-story -->
<!-- to scope interaction specs, test helpers, and implementation to the correct input methods. -->

- **Target Platforms**: Web (primary, itch.io), PC desktop (secondary)
- **Input Methods**: Keyboard/Mouse
- **Primary Input**: Keyboard/Mouse (WASD movement + mouse aim)
- **Gamepad Support**: None
- **Touch Support**: None
- **Platform Notes**: Must run at 60fps in modern desktop browsers (Chrome, Firefox, Edge). UI must be hover-friendly (mouse) and keyboard-navigable. No mobile/touch support at launch. Web build size budget: aim under 30 MB compressed.

## Naming Conventions

- **Classes**: PascalCase (e.g., `PlayerController`)
- **Variables**: snake_case (e.g., `move_speed`)
- **Signals/Events**: snake_case past tense (e.g., `health_changed`, `weapon_picked_up`)
- **Files**: snake_case matching class (e.g., `player_controller.gd`)
- **Scenes/Prefabs**: PascalCase matching root node (e.g., `PlayerController.tscn`)
- **Constants**: UPPER_SNAKE_CASE (e.g., `MAX_HEALTH`, `ROUND_DURATION_SEC`)

## Performance Budgets

- **Target Framerate**: 60 fps
- **Frame Budget**: 16.6 ms
- **Draw Calls**: ~200 (2D web target — keep low for browser performance)
- **Memory Ceiling**: ~256 MB peak runtime (browser tab budget)
- **Web Build Size**: target under 30 MB compressed (`.wasm` + `.pck`)

## Testing

- **Framework**: gdUnit4
- **Minimum Coverage**: 70% for Logic-tier code (formulas, AI behavior trees, state machines)
- **Required Tests**: Combat formulas (damage, knockback), bot AI behavior tree decisions, danger-zone shrink timing, weapon pickup/drop logic
- **CI Command**: `godot --headless --script tests/gdunit4_runner.gd` (configured by `/test-setup`)

## Forbidden Patterns

<!-- Add patterns that should never appear in this project's codebase -->
- [None configured yet — add as architectural decisions are made]

## Allowed Libraries / Addons

<!-- Add approved third-party dependencies here -->
- [None configured yet — add as dependencies are approved]

## Architecture Decisions Log

<!-- Quick reference linking to full ADRs in docs/architecture/ -->
- **ADR-0001** (2026-07-05, Accepted): Stickman locomotion — velocity-lerp steering (`linear_velocity.lerp(desired, min(K·delta, 1))`, K=10), no hard speed clamp. Replaces the broken steering-force model; prototype-validated. → `docs/architecture/adr-0001-stickman-locomotion-velocity-lerp.md`

## Engine Specialists

<!-- Written by /setup-engine when engine is configured. -->
<!-- Read by /code-review, /architecture-decision, /architecture-review, and team skills -->
<!-- to know which specialist to spawn for engine-specific validation. -->

- **Primary**: godot-specialist
- **Language/Code Specialist**: godot-gdscript-specialist (all .gd files)
- **Shader Specialist**: godot-shader-specialist (.gdshader files, VisualShader resources) — critical for the Crayon Wobble shader (Visual Identity Anchor)
- **UI Specialist**: godot-specialist (no dedicated UI specialist — primary covers all UI)
- **Additional Specialists**: godot-gdextension-specialist (GDExtension / native C++ bindings only — not expected for MVP)
- **Routing Notes**: Invoke primary for architecture decisions, ADR validation, and cross-cutting code review. Invoke GDScript specialist for code quality, signal architecture, static typing enforcement, and GDScript idioms. Invoke shader specialist for the Crayon Wobble shader and any material/post-process work. Invoke GDExtension specialist only when native extensions are involved.

### File Extension Routing

<!-- Skills use this table to select the right specialist per file type. -->
<!-- If a row says [TO BE CONFIGURED], fall back to Primary for that file type. -->

| File Extension / Type | Specialist to Spawn |
|-----------------------|---------------------|
| Game code (.gd files) | godot-gdscript-specialist |
| Shader / material files (.gdshader, VisualShader) | godot-shader-specialist |
| UI / screen files (Control nodes, CanvasLayer) | godot-specialist |
| Scene / prefab / level files (.tscn, .tres) | godot-specialist |
| Native extension / plugin files (.gdextension, C++) | godot-gdextension-specialist |
| General architecture review | godot-specialist |
