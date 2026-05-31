import Turnstile.Rpc
import Turnstile.Schema
import Turnstile.Dsl
import Turnstile.Mcp

/-!
Turnstile — an ergonomic framework for building MCP servers in Lean 4.

See `ARCHITECTURE.md` for the layered design. This root module re-exports the
wire layer (`Turnstile.Rpc`) and the MCP protocol face (`Turnstile.Mcp`).
-/
