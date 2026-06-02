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

## Status

**M1 (working).** A stdio MCP server over JSON-RPC 2.0 — `initialize`,
`tools/list`, `tools/call`, `ping`. A tool is defined from an ordinary Lean
type: `FromJson` decodes the call and a derived `ToJsonSchema` produces the
advertised `inputSchema`, so there is no hand-written JSON Schema and malformed
arguments are rejected at the boundary.

```lean
structure GreetArgs where
  name : String
  deriving FromJson, ToJsonSchema

def greet : Tool :=
  Tool.typed "greet" "Say hello to someone."
    (fun (a : GreetArgs) => pure (textResult s!"Hello, {a.name}!"))

def main : IO Unit := Server.run { tools := [greet] }
```

**M2 (working).** A real tool surface runs on Turnstile:
[Tropical](https://github.com/willishoke/tropical) — a realtime audio
synthesis language — drives its MCP server through a native Lean 4 front
door built on Turnstile
([`lean/Main.lean`](https://github.com/willishoke/tropical/blob/main/lean/Main.lean)).
Its whole tool surface — 23 tools plus resources and prompts — is authored
as typed `tool_args` structures whose schemas are derived, not hand-written;
each call is decoded and validated against its type at the boundary and then
relayed to the engine. Tropical pulls Turnstile cross-repo via Lake, so it
exercises the framework as a real downstream consumer. (Two of those tools,
`Replicate` and `StartAudio`, are mirrored here in
[`Turnstile/Examples.lean`](./Turnstile/Examples.lean) with compile-time
`#guard` golden checks pinning the derived schema.)

Validation is structural only so far — the refinement-typed `Validate` layer
(proof-carrying admissibility) is **M3**. See [ARCHITECTURE.md](./ARCHITECTURE.md)
for the full sequencing.

Build: `lake build`; run the demo server on stdio: `lake exe turnstile`.

## License

MIT © Willis Hoke
