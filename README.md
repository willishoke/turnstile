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

Early — design stage. See [ARCHITECTURE.md](./ARCHITECTURE.md) for the layered
design, the validation model, and the build sequencing.

## License

MIT © Willis Hoke
