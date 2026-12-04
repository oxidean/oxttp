# History redaction surfaces (post-#47, WI-0028 / issue #50)

Status: **closed**. All six surfaces below were absorbed into PR #47's
review rounds (machinery names updated accordingly: `frag_value_redact_d`,
`secret_segment_term`, `ui_pure`/`all_var_refs`, `redact_json_value`,
`subst_once`+`scope_prepared`). Item 6 was superseded — send-time
substitution is single-pass, so `subst_iter` was removed rather than
raised; history mirrors the wire. Survey kept for provenance.

Read against `fix/redacted-history-secrets` @ 2e3ebf9 (PR #47) — the
redaction machinery below does not exist on main until that merges.
WI-0028 branches after #47 lands.

## Machinery map (core/collection/collection.oxl)

- `encode_mode(r, redact)` ~L2413 — single redaction pass over the
  PRequest tree; `marshal_redacted` wraps it for history.
- `redact_url_sv(u, svars)` ~L2164 — userinfo strip + query-pair walk;
  `pair_name_secret` → `secret_var_name_dec` (percent-decode then
  classify), `query_region`, nested-URL decode/re-encode via
  `dec_keep_dollar`.
- `secret_var_name(n)` ~L1244 — substring list (secret, token,
  session, jwt, bearer, credential, password, passwd, passphrase,
  passcode, apikey, accesskey, privatekey, secretkey, sessionkey,
  encryptionkey, signingkey, sshkey, pwd, passkey) + segment-matched
  `pass`/`key` with punctuation/camel/digit boundaries.
- `redact_value_sv` ~L2064 — free-value classifier: URL kind →
  redact_url; `?`-tail kind → prefix + tail redact; `=` +
  `pairtext_ok` → pair-text path; else `redact_free_prefix`.
- `subst_iter` ~L1673 — up to 8 `env.substitute` passes over a
  variable_scope layer; `scope_resolve` uses it for names.
- `secret_cred_vars`/`ns_refs`/`url_cred_refs`/`free_cred_refs`/
  `scope_val_cred_refs` ~L2085-2400 — $-ref dependency walk that
  drops literal secret-named `variable_scope.variables` entries.
- encode_mode call sites: url L2436, headers L2443-2460
  (`cred_header`/`secret_var_name` + `has_var_ref` keep), params,
  form_data L2504+, multipart L2530+, body.content L2499,
  graphql L2577+, grpc L2590+.

## Residual surfaces (issue #50)

1. **URL fragments** — `redact_url_sv` masks query pairs only; the
   `#fragment` survives verbatim in `url:` and `HistEnt.url`.
   OAuth implicit flow puts `access_token`/`id_token`/`code` there.
   Fragments never hit the wire but persist to disk JSON.
   *Design q:* fragment pair-walk reuse of `redact_url_sv` tail logic,
   or treat whole fragment as sensitive when it parses as pairs?

2. **Secret-name heuristic gaps** — names not in the substring list
   and not segment `pass`/`key`: `code` (authorization_code),
   `sig`/`signature`, `pwd` is covered but `otp`, `creds`, `csrf`,
   `auth`, `pin`, `salt`? are not. Hit surfaces: query pairs
   (`?code=…`, `X-Amz-Signature` → `signature` contains no listed
   substring? — check: "signature" contains none of the listed
   terms; `signingkey` is listed but bare `signature` is not),
   headers (`X-Auth`, `Stripe-Signature`), scope var names.
   *Design q:* extend substring list vs segment-match additions;
   substring growth worsens the over-match tail (item 5).

3. **Mixed literal+template userinfo** — `https://$U:s3cret@host/`:
   `strip_url_userinfo` keeps any `$`-containing userinfo as a
   template; the literal password half leaks. Same shape in query
   values (`?api_key=$K:suffix` → `has_var_ref` keep rule).
   *Design q:* split userinfo on ':' — mask literal halves, keep
   template halves? Or mask whole userinfo when ANY half is literal?

4. **Structured bodies** — `graphql.variables` (JSON string) and
   `grpc.message` emit verbatim under redact; `body.content` gets
   `redact_value_sv` which is text-shape based — a JSON
   `{"password": "***"}` inside content only redacts if the whole
   value pairtext/url-matches. *Design q:* JSON parse + walk masking
   secret-named keys (json pkg exists — protojson/json in core);
   fallback to current text path on parse failure. Covers graphql
   variables AND raw JSON bodies AND grpc.message uniformly.

5. **Substring over-match** — `monkey`, `keyboard`, `passage`,
   `bypass`, `tokenizer` hit the substring list (`key` is
   segment-matched but `monkey`/`keyboard` contain... verify:
   "keyboard" contains "key" substring — but `key` is NOT in the
   substring list, it's segment-matched; however `passage`/`bypass`
   contain "pass"? `pass` is also segment-only. Actual over-match
   risk: `tokenizer` contains "token" substring → MATCHES. `sessionid`
   fine. So the live over-matches are compounds of the substring
   terms: tokenizer, tokenise, sessionize?). Safe direction (over-
   redact) but noisy — a `tokenizer` param gets `***`.
   *Design q:* accept noise (document) vs tighten to segment+camel
   boundaries for the short ambiguous terms.

6. **`subst_iter` 8-pass cap** — deep `$A→$B→…→$I` chains (>8) stop
   resolving; send-time resolution order may still substitute, so
   history under-redacts vs what the wire carried. *Design q:*
   raise cap, detect fixpoint differently, or accept+document.

## Non-goals / pins

- Free-form prose bodies stay verbatim (documented in #47).
- `$`-template values are kept by design — they name variables, not
  literals; the dependency walk (`secret_cred_vars`) handles the
  literal side.
- Redaction is history-only; `encode`/`save_file` keep secrets.
