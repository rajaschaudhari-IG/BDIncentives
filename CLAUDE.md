# CLAUDE.md

Read `README.md` first (policy, data rules, app rules), then `docs/MASTER_PROMPT.md` before changing the app.

- `frontend/index.html` is the whole app. Keep `backend/queries/*.sql` identical to the `SQL_BD`, `SQL_CAMP`, `SQL_REV` strings in it.
- Never change payout logic during a UI change; run a before/after regression of payout outputs.
- No staff email addresses, credentials or tokens in any file: this may be a public repo.
- Prefer the smallest complete change.
