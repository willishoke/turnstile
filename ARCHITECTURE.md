# Turnstile — Architecture

> Build MCP servers in Lean 4 where every boundary carries a proof.

This document describes what Turnstile is, the gap it fills, and the layered
design it follows. v0.1.0 ships the structural framework — the typed
tool/resource/prompt surface over stdio JSON-RPC — and is proven out by a real
downstream consumer. The capability that gives the project its name,
proof-carrying boundaries, is the v0.2 target. Where something is not yet built,
this document says so; see [Release status and roadmap](#release-status-and-roadmap).

## What Turnstile is — and is not

Turnstile is an **ergonomic framework for building [Model Context
Protocol](https://modelcontextprotocol.io) servers in Lean 4**. You define a
tool as a typed Lean function; Turnstile derives the wire schema, decodes and
validates incoming requests, and dispatches to your handler. It is the
Lean-native analogue of Python's [FastMCP](https://github.com/jlowin/fastmcp)
or the Haskell [`mcp`](https://hackage.haskell.org/package/mcp) package.

Turnstile is **not** a server that exposes Lean *to* an LLM. Projects like
`lean-lsp-mcp` and `lean-mcp` wrap the Lean compiler/Mathlib as a tool an agent
can call — they put Lean *behind* an MCP boundary. Turnstile is the opposite
polarity: it is the library you write MCP servers *in*. The name space is
crowded and confusing, so this distinction is load-bearing:

| Project              | Direction                              |
|----------------------|----------------------------------------|
| `lean-lsp-mcp`, `lean-mcp` | expose Lean *to* an agent (Lean behind MCP) |
| **Turnstile**        | author MCP servers *in* Lean (Lean implements MCP) |

## Why it exists

The "type *is* the API" idea is old and well-served elsewhere — Servant has
done type-driven web APIs with derived OpenAPI since ~2015, FastMCP powers a
large fraction of MCP servers in Python, and `fastapi-mcp` already projects a
typed web API onto an MCP surface. **Lean has none of this.** Porting the
well-trodden plumbing is most of the work and is deliberately unoriginal.

The one thing Turnstile does that the prior art structurally cannot is the
reason it's worth building: **provable boundaries**. Lean's dependent types let
a request contract carry a *proof*, not merely a shape. Servant is type-level
but not dependently typed; Pydantic validates structure and coerces. Neither
can express "this handler only runs on inputs for which property `P` has been
*proved*, and the proof is in scope in the handler body." That capability is
the project's thesis, and it is aimed at an audience — Lean practitioners — who
already have the proof tolerance to use it.

Positioning, in one line: not "guardrails for your LLM," but **provable
boundaries**.

## Layered design

Turnstile is a stack of structure-preserving layers. Lower layers know nothing
of MCP; the MCP-specific surface is thin and sits on top. The intent is that
each layer is independently testable and that the bottom of the stack could one
day carry a second protocol face (e.g. a REST + OpenAPI emitter) without being
rewritten.

```
Layer 0  async IO / event loop
           Std.Internal.Async (libuv-backed, Lean ≥ 4.17).
           Consumed, never built.
Layer 1  transport
           stdio (newline-delimited JSON-RPC), shipped in v0.1.0.
           streamable HTTP/SSE is a later target.
Layer 2  JSON codec + schema
           ToJson/FromJson (Lean core `deriving`) for the codec;
           a Turnstile-provided JSON-Schema deriver for tool manifests.
           Structural only — no proofs live here.
Layer 3  typed handler abstraction
           a tool / resource / prompt is "validated input -> output + metadata".
           color-blind: it does not bake in "MCP tool" or "HTTP endpoint".
Layer 4  MCP protocol face
           JSON-RPC dispatch, capability negotiation, the MCP method set
           (initialize, tools/list, tools/call, resources/*, prompts/*),
           and the ergonomic tool-definition surface developers actually touch.
```

Naming hygiene follows the same rule throughout: layers 0–3 are rate-, color-,
and protocol-agnostic where it is free to be so. "Transport", "handler",
"schema", and "boundary" are not MCP-specific concepts and are not named as
though they were.

## The validation model — the central design decision

Request handling has **two distinct failure channels**, and conflating them is
the most common way these frameworks go wrong:

1. **Decode** — is the payload well-formed? `JSON → Except DecodeError T`.
   Structural, shape-level, the same job Pydantic does. This is always present.
2. **Validate** — is the well-formed value *admissible*? This is where
   "provable boundaries" lives, and it is **optional and layered on top**.

### Default path: structural parity

The default Turnstile path uses Layer 2 only: derive a schema, decode to `T`,
dispatch. **No `Decidable`, no `Prop`, no proof terms.** This is exact FastMCP
parity and is everything needed to stand up a working server — it is what
v0.1.0 ships. FastMCP and Pydantic prove nothing; neither does this path. It is
frictionless and never requires the author to understand Lean's proof layer.

### Optional path: provable boundaries

For the contracts that warrant it, an input may be a refinement `{x : T // P x}`
where `P` encodes a real semantic invariant. The handler then receives a value
*carrying a proof* of `P`, not a re-checked blob.

The crucial design choice here is that the validating abstraction is **not bare
`Decidable`**. `Decidable P` is a yes/no oracle: `isFalse (h : ¬P)` gives you a
*proof that validation failed*, which is useless to a client who needs "field
`amount` must be positive, got `-3`". The boundary needs something that both
**decides and explains**. The intended shape is closer to:

```
class Validate (P : α → Prop) where
  run : (x : α) → Except (List FieldError) (Subtype P)   -- decide + diagnose
```

with instances that **auto-discharge** the structural/atomic cases (so the
author pays nothing for them) and compose over `∧` / `∨` / bounded `∀`, leaving
a hand-written obligation *only* for the genuinely semantic atom the author
actually cares about.

### Why `Decidable` alone is not enough — the surface area

The refinement type `{x // P x}` collapses several independent axes into one
syntactic form, and the framework's real job is surfacing what the type erases:

- **Decidability** — `0 < n` is decidable; `∀ m : Nat, Q m` is not. A perfectly
  reasonable predicate can have *no* instance, and instance-synthesis failure is
  opaque. Turnstile must fail *legibly* here, not dump a raw synthesis error on
  a newcomer.
- **Computability** — many true `Decidable` instances are noncomputable or go
  through `Classical.dec`; they typecheck and then cannot produce a runtime
  witness. These must be rejected, not silently accepted.
- **Cost** — the decision procedure runs at runtime on attacker-controlled
  input. `List.Sorted` is O(n); a naive `∀ i j, …` is O(n²); a primality check
  on a supplied 2048-bit number is a DoS. The refinement guarantees correctness
  and says nothing about cost. Cheap structural pre-bounds must gate expensive
  predicates (relying on `And.decidable` short-circuiting left-to-right).
- **Diagnosis** — yes/no is not an error report; see above.

The guiding principle, which matches the culture of the target audience: a
developer should never be made to prove `Validate (wellFormedBody x)` — that
must be free — but *should* be expected to supply a **computable, cost-bounded,
diagnostic** decision procedure for the one semantic atom that is the point.
Auto-discharge owns the boring obligations; the author owns only the meaningful
one. Get that split right and the proof obligations feel like continuity, not
tax. Get it wrong and even proof-loving users walk.

## Release status and roadmap

The structural framework and the proof-carrying layer are deliberately
decoupled: the framework is useful on its own, and the proof layer is added
once there is a concrete consumer to motivate which invariants are worth
proving.

### v0.1.0 — the structural framework (shipped)

stdio transport, JSON-RPC dispatch, `deriving`-based codec and JSON-Schema
emission, the tool/resource/prompt handler registry, and the ergonomic
tool-definition surface — the `tool_args` DSL, where doc-comments become field
descriptions, a `where` bound becomes a `minimum`, and `Option` fields are
optional. No proofs are involved; this is a usable FastMCP-for-Lean on its own.

It is exercised by an external consumer. The
[Tropical](https://github.com/willishoke/tropical) synth's MCP interface runs on
Turnstile through a native Lean front door
([`lean/Main.lean`](https://github.com/willishoke/tropical/blob/main/lean/Main.lean))
that exposes its full surface — 23 tools plus resources and prompts — as typed
`tool_args` structures with derived schemas, validates each call at the
boundary, and relays to the existing engine. Tropical depends on Turnstile as a
Lake git dependency, so it uses the framework from outside this repo rather than
as an in-tree example.

### v0.2 — provable boundaries

The `Validate` layer described above, motivated by the genuinely semantic
invariants in the Tropical surface (type-correct wiring, acyclic graphs) rather
than designed in a vacuum. The proving ground is a single end-to-end
refinement-typed tool: predicate → auto-derived structural discharge → handler
receiving the proof, with the boring obligations discharged for free. If that
holds up, the differentiator is real.

## Packaging

- Repo `turnstile`; Lake package and root module `Turnstile`; `import Turnstile`.
- Consumed via Lake as a git dependency today
  (`require turnstile from git "…"`), which is how Tropical depends on it. A
  listing on [Reservoir](https://reservoir.lean-lang.org), Lean's package index,
  is planned.
- If a family emerges (low-level protocol SDK, ergonomic layer, a future
  non-MCP face), `Turnstile` is the umbrella and the pieces live under it
  (`Turnstile.Rpc`, `Turnstile.Server`, …) rather than as `*-mcp` siblings.

## Open questions

- **Transport maturity.** Is Lean's libuv-backed async/HTTP stack ready for a
  streamable-HTTP transport, or does stdio remain the only safe target for now?
- **Schema derivation reach.** The JSON-Schema deriver covers the cases the
  Tropical surface needs; how far it generalizes across arbitrary nested and
  recursive types is still being mapped.
- **Auto-discharge reach.** Can the structural shell genuinely vanish for the
  common case, leaving only the semantic atom? This is the central bet of the
  provable-boundaries layer — the risk is not proof-aversion but whether the
  boring obligations can be made to cost zero.
