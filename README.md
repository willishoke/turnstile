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

Validation is structural only so far — the refinement-typed `Validate` layer
(proof-carrying admissibility) is **M3**. Next is **M2**: porting a real tool
surface onto Turnstile. See [ARCHITECTURE.md](./ARCHITECTURE.md) for the full
sequencing.

Build: `lake build`; run the demo server on stdio: `lake exe turnstile`.

## License

MIT © Willis Hoke
