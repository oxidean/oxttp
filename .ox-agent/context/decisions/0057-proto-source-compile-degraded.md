# ADR-0057 — `.proto` source compilation degrades; descriptor sets and reflection carry the schema

- Status: accepted
- Date: 2026-11-28
- Work item: WI-0021 (M4e gRPC and WebSocket protocol support)

## Context

Corpus §7.3: the Proto tab takes `.proto` source (compiled in-app via
`bufbuild/protocompile` upstream) or serialized descriptor sets
(`.protoset/.binpb/.pb`); an empty Proto tab means server reflection.
protocompile is a full compiler — lexer, parser, linker, option and
extension resolution, ~30k lines of Go. oxl std has no protobuf anything;
`std/net/grpc` explicitly leaves descriptors and protojson to the
application. Everything else in §7.3 — reflection v1/v1alpha, descriptor
sets, protojson with default-valued fields, streaming cardinality — is
reachable because reflection responses themselves arrive as serialized
FileDescriptorProtos, so the descriptor machinery is required either way.

## Decision

1. Build `core/proto`: protobuf wire encode/decode, FileDescriptorSet
   parsing, descriptor registry (message/field/enum/oneof/map lookup,
   nested types, `google.protobuf.Any` resolution), protojson
   marshal/unmarshal against dynamic descriptors
   (`EmitDefaultValues` on replies per corpus), and the reflection
   client (v1 then v1alpha; hand-wired fixed schemas).
2. `.proto` *source files* in `proto.files` degrade with a hard error at
   send time (upstream errors at send, we mirror the timing): the error
   names the file and the workaround —
   `protoc --descriptor_set_out` / `buf build` to a `.protoset`. The
   loading path (`ProtoSet.Abs`, import-name resolution, "each file
   under one import path" validation) is implemented verbatim so a
   future compiler slots in without client changes.
3. The deviation is recorded in the spec, the parity matrix, and the
   corpus deviation notes — never silent (ADR-0006/0024 spirit).
4. Reflection is re-fetched on every send when the Proto tab is empty
   and never cached across sends (corpus); proto-file schemas cache
   within a send only.

## Consequences

- Users of `.proto` source must pre-compile; the error teaches them how.
  This is the single largest deliberate deviation in M4e.
- A future oxl-native `.proto` compiler (or upstream protocompile port)
  is purely additive behind the load path.
- Reflection-only workflows (the common case against grpcurl-style
  servers) are fully corpus-faithful.
