# System Architecture

## 1. Conceptual Layers (`L5 -> L1`)

| Layer | Module |
| :--- | :--- |
| **`L1`** | `sys` |
| **`L2`** | `toolkit` |
| **`L3`** | `lifecycle` |
| **`L4`** | `platforms` |
| **`L5`** | `<game>` |

---

## 2. Non-Negotiable Implementation Rules

1. **FFI & GC Safety:** Always use `safecast`/`safeoffset` inside callbacks, anchor LuaJIT FFI buffers passed to C pointers in `_G`, and pass integer `0`/`1` (never Lua booleans) to 1-bit FFI bitfields.

2. Official Luajit repo contains newer arithmetic operators; ignore older Luajit 2.1
