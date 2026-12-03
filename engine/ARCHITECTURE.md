# System Architecture

This ecosystem is divided into three repositories across five strict dependency layers. The architecture prioritizes clear boundaries at the bottom and radical self-containment at the top.

## Repository Topology

* **repo1 (Emulators):** Raw FFI interfaces, C execution hooks, and emulator bindings (`libretro-fceumm`).
* **repo2 (Engine):** The complete patching API framework (`Layers 1–4`).
* **repo3 (Modders):** Live workspace for game-specific mods, hacks, patches, and debuggers (`Layer 5`, e.g., `zelda1-nes`).

---

## Layer Hierarchy & Dependency Flow

Dependencies flow strictly downward (`L5 → L1`). Lower layers must never import from or depend on higher layers.

| Layer | Name | Core Focus | Litmus Test |
| :--- | :--- | :--- | :--- |
| **L5** | `hacks` | Self-contained, game-specific scripts | Is it game-specific, self-contained, and written to be human-readable? |
| **L4** | `platforms` | Console & emulator abstractions | Does it know what a console, frame, or savestate is? |
| **L3** | `lifecycle` | Time, execution & state survival | Does it hold live execution state, active hooks, or hot-reload lifecycles? |
| **L2** | `toolkit` | Safe, reusable building blocks | Is it safe, domain-agnostic helper logic built on L1/L2? |
| **L1** | `sys` | Stateless FFI & OS primitives | Does it touch raw FFI/OS without remembering anything between calls? |

---

## Layer Specifications

### L0: LuaJIT (SVN) — *ignore mainline 2.1*
* **Non-Standard Lua Syntax:** Supports ternary (`a ? b : c`), compound assignments (`+=`, `-=`), `!=`, and bitwise operators (`&`, `|`, `>>`, `<<`, `~`).
* **Indexing Convention:** Because C/FFI pointers are 0-based and Lua tables are 1-based, prefix 0-based offsets/indices with `c_` when mixing both.

### L1: `sys` (Stateless Primitives)
* **Scope:** Bottom-level plumbing—raw FFI casts (`safecast`), memory allocation/copy (`fastmem`), monotonic clocks (`time`), file timestamps (`filetime`), global exposure (`globals`), and relative module loading (`incsrc`).
* **Constraint:** Zero engine awareness. Knows nothing about upper floors and holds no state between calls.

### L2: `toolkit` (Framework Utilities)
* **Scope:** High-level, safe, domain-agnostic utilities used by both platforms and modders (`aob_scan`, `create_dispatcher`, `memcmp`, `printf`/`hexrow`, `validate_schema`).
* **Constraint:** Built strictly on L1 and L2. Never invert the dependency chain.

### L3: `lifecycle` (Execution Environment)
* **Scope:** 3-phase execution hooks (`hooks`), persistent state across reloads (`persist`), and disk-polling hot-reloads (`reload`).
* **Two-Tier Teardown Contract:**
  * `core_reload`: Persistent L4 engine teardown (clears `pc_hook`, `pre_frame`, `post_frame`, `loadstate`, `savestate`).
  * `on_reload`: Transient L5 mod teardown (cleared and re-registered by L5 scripts every reload).
  * `persist(key, default)`: Survives hot-reloads via `_G.MOD_REGISTRY`.

### L4: `platforms` (Console Abstractions)
* **Scope:** Emulator-specific operations wrapping `repo1` FFI bindings into unified console APIs (`cpu`, `memory`, `ppu`, `mapper`).
* **Host Entrypoints (invoked by `repo1` C core):**
  * `emu.cpu_run()` — drives per-opcode `pc_hook` (`cond`, `pre`, `post`) and `CPU_WAIT`/`CPU_FAST`/`CPU_SKIP` flags.
    * *Spin-Wait Contract:* `cpu.wait()` burns 1 cycle **without** advancing `PC`, re-entering `pre_run(_pc)` on the next cycle until the condition clears (used for scanline/HBlank polling)
  * `emu.pre_frame_run()` — runs `check_hot_reload()` and `pre_frame` dispatchers before frame emulation.
  * `emu.post_frame_run()` — runs `post_frame` dispatchers and hook compaction after frame emulation.
  * `emu.loadstate_run()` / `emu.savestate_run()` — triggers `emu.loadstate` and `emu.savestate` dispatchers.

### L5: `hacks` (Modder Workspace — repo3)
* **Bypass Rule:** Modders can access any floor (`L1–L4`), provided they stay within reason, understand the exact mechanics, and have a valid technical justification (such as a specific performance path or hardware bypass).
* **Hot-Reloading Boundary:** `_G._incsrc_registry.locked` unlocks at the end of `engine/_init.lua`; every script loaded afterward is tracked for live disk hot-reloading.
* **Design Philosophy:**
  * **Smart Redundancy:** Assume AIs will rewrite everything and power users will tear down `repo2` and `repo3`. Keep hacks self-contained and intentionally expose implicit boilerplate rather than hiding it behind deep abstractions.
  * **Documentation as the Primary Asset:** Code in high-velocity AI domains is ephemeral, but clear documentation outlives the project. Treat L5 scripts as human-readable technical drafts—the living equivalent of translating raw IPS and ASM patches into readable documentation.

---

## Conventions & Guidelines

### For Agents
* Run a diff between old and updated files; look for mistakes, GC/FFI lifetime hazards, and practical changes.
* Keep formatting and naming consistent with AI-first readability.
* Remember that any piece of code across repos may be rewritten by the next person or agent—keep interfaces simple and self-explanatory.

### For Users
* Treat AIs as high-level compilers—keep intent and purpose clear rather than over-engineering abstractions.
* Redundancy is fine; just avoid fragile shifting inline offsets when managing ROM/RAM patches directly.
* Hacks and patches will intentionally break hardware rules on purpose via low-level High-Level Emulation (HLE) bypasses.

> **Disclaimer:** AI wrote the vast majority of everything across the entire collection.

--

## Unexplored Future

Currently stops at L5 (person - AI copilot)

Smart thing to do is extend automation further:
- L5 = primitives
- L6 = workers
- L7 = godel
- L8 = intent (person - AI copilot)
