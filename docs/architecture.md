# Architecture

- Modular monolith; Android-first; offline-first.
- UI must not execute SQL or mutate balances directly.
- Feature flow: Presentation -> Application -> Domain -> Data.
- Ledger is authoritative. Any balance projection is rebuildable.
- Posted journals are immutable; corrections use reversal entries.
- Money is integer minor units; never use float/double for financial arithmetic.
