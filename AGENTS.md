# Commit messages

- Write `[scope: ]Summary`. Use at most one lowercase scope, never a path. For host-specific configuration, use the host name; otherwise use the file stem, module name, or directory name. If no single name fits, omit the scope.
- Start the summary with an imperative verb and name the concrete change. Capitalize the first letter; lowercase the rest, including project names and acronyms. Preserve the exact case of literals.
- Keep the subject to one line with no trailing period. Aim for 72 characters or fewer without dropping useful search terms.
- Omit the body unless a relevant issue link or brief note adds context. Keep generated revert and bot messages as-is.
