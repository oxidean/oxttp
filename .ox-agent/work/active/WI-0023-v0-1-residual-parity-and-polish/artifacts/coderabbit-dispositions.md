# CodeRabbit review dispositions — PR #38

Review on `23ca2c1` returned CHANGES_REQUESTED: 6 major threads +
17 minors in the review body. Fixes land in the CodeRabbit-fix batch
on `feat/wi-0023-residual-parity-and-polish`.

## Major threads

| Thread | File:line | Disposition |
|---|---|---|
| PRRT_kwDOVx1lRM69PRJB | send.oxl:42 digest `uri` on redirected 401 | **Fixed** — `send_authed` hashes the request-target `eff_digest_req` recovers from `resp.req_head` (the wire request line of the challenged exchange), falling back to the draft URL. New test `test_send_authed_effective_url_uri`. |
| PRRT_kwDOVx1lRM69PRJD | send.oxl:46 Set-Cookie not carried to retry | **Fixed** — challenge `Set-Cookie` name=value pairs (attributes stripped) merge onto the retry's `Cookie` header, per corpus §7.6 "cookies re-attached". New test `test_send_authed_challenge_cookie_carried`. |
| PRRT_kwDOVx1lRM69PRJE | send.oxl:48 file-body identity re-check on retry | **Deferred — documented degradation.** oxl 0.26.0 has no `os.stat`; a file cannot be re-identified by size/mtime before resend. Upstream issue filed: https://github.com/oxidean/oxl/issues/241. Tracked in `artifacts/spec.md` residual-parity notes. |
| PRRT_kwDOVx1lRM69PRJF | digest.oxl:21 multi-scheme WWW-Authenticate | **Fixed** — `digest_challenge` scans the header list and parses scheme-boundary-aware, so `Basic realm=…, Digest realm=…` in one header yields the Digest params. New tests in `digest_test.oxl` + `send_digest_test.oxl`. |
| PRRT_kwDOVx1lRM69PRJG | digest.oxl:100 OWS after `=` in params | **Fixed** — `dig_params` skips OWS before the value, decodes quoted-pairs, and trims ws inside qop lists. |
| PRRT_kwDOVx1lRM69PRJH | render.oxl:768 export dialog clips long commands | **Fixed** — `curl_export` now emits one logical flag per line joined with ` \` continuations (canonical multi-line curl; re-imports cleanly); the viewport also re-clamps `top` when the pane shrinks. |

## Minors (review body) — all actioned

- **digest**: empty-username gate dropped (`send_authed` no longer
  skips 401 handling when username is empty — the server asked for
  credentials, an empty username is still a credential attempt);
  quoted-string outputs now escape `\`/`"` via `dqs`.
- **cli/exec.oxl**: duplicated ~90-line digest parser deleted;
  `digest_challenge`/`digest_authorization` delegate to the fixed
  `core/http` implementation (one grammar, both send paths). The
  401-record path rides `resp.stream_error` — already surfaced via
  `run_resp_failed` → `streamError` in reports.
- **curlexp.oxl**: fragment split before query-param insertion;
  `url.queryescape` on both form components; `-F` grammar escaping
  (`fesc`: `\`, `;`, `,`); non-file parts keep `filename`/`type`
  metadata via `-F` when present (else `--form-string`); empty
  multipart exports `-H Content-Type: …; boundary=` + `--data-raw
  --<boundary>--` using `http.MP_BOUNDARY`; `--head` for HEAD;
  `--data-raw` when body content leads with `@`; `-X` emitted when a
  body rides a GET (prevents curl upgrading to POST); `curl_abs`
  resolves `coll_dir`-relative paths through `os.fullpath`.
- **Deferred with disposition**: shared retry/timeout budget — the
  transport does not expose a deadline the retry can consult; noted
  in spec.md residuals.
