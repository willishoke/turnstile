# Turnstile

**`⊢` Build MCP servers in Lean 4 where every boundary carries a proof.**

Turnstile is an ergonomic framework for building [Model Context
Protocol](https://modelcontextprotocol.io) servers in Lean 4 — the Lean-native
analogue of Python's [FastMCP](https://github.com/jlowin/fastmcp). Define a tool
as a typed Lean function; Turnstile derives the wire schema, decodes and
validates the request, and dispatches to your handler.

Its one distinguishing capability: **provable boundaries.** Where Pydantic
validates shape and Servant checks types, Lean's dependent types let a request
contract carry a *proof*. A handler can be made to run only on inputs for which
a semantic property has been *proved* — with that proof in scope in the handler
body. Not guardrails for your LLM; provable boundaries.

> **Not** to be confused with `lean-mcp` / `lean-lsp-mcp`, which expose Lean
> *to* an agent. Turnstile is the library you write MCP servers *in*.

## v0.1.0

A working stdio MCP server over JSON-RPC 2.0 — `initialize`, `tools/list`,
`tools/call`, `ping`, plus `resources/*` and `prompts/*`. A tool is defined
from an ordinary Lean type: `FromJson` decodes the call and a derived
`ToJsonSchema` produces the advertised `inputSchema`, so there is no
hand-written JSON Schema and malformed arguments are rejected at the boundary.

```lean
structure GreetArgs where
  name : String
  deriving FromJson, ToJsonSchema

def greet : Tool :=
  Tool.typed "greet" "Say hello to someone."
    (fun (a : GreetArgs) => pure (textResult s!"Hello, {a.name}!"))

def main : IO Unit := Server.run { tools := [greet] }
```

The `tool_args` DSL reads further schema detail straight from the definition:
doc-comments become field descriptions, a `where` bound becomes a `minimum`,
and `Option` fields are optional rather than required.

The release is exercised by a real downstream consumer.
[Tropical](https://github.com/willishoke/tropical) — a realtime audio synthesis
language — drives its entire MCP interface (23 tools plus resources and prompts)
through a native Lean 4 front door built on Turnstile
([`lean/Main.lean`](https://github.com/willishoke/tropical/blob/main/lean/Main.lean)).
Tropical depends on Turnstile as a Lake git dependency, so the framework is used
from outside its own repo, not just in-tree. Two of those tools — `Replicate`
and `StartAudio` — are mirrored in
[`Turnstile/Examples.lean`](./Turnstile/Examples.lean) with compile-time
`#guard` checks that pin the derived schema.

Build: `lake build`; run the demo server on stdio: `lake exe turnstile`.

## Roadmap

The capability the tagline promises — **provable boundaries** — is the focus of
the next release. Today every request is decoded and structurally validated;
v0.2 adds an optional refinement-typed `Validate` layer, so a handler can
require that a semantic property has been *proved* of its input, with the proof
in scope in the handler body. [ARCHITECTURE.md](./ARCHITECTURE.md) covers the
design and the open questions.

## License

MIT © Willis Hoke
