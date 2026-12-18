#!/bin/bash
# Invoked from the SDK root with the path of a fresh consumer.
set -euo pipefail
consumer=${1:-Examples}
flags=(--package-path "$consumer" --disable-sandbox --build-system native -j 5 -Xswiftc -warnings-as-errors -Xswiftc -strict-concurrency=complete)
swift build "${flags[@]}"
bin=$(swift build "${flags[@]}" --show-bin-path)
"$bin/PanelExample"
"$bin/ProviderExample" "$(cat Fixtures/request.json)"
"$bin/CommandExample" "$(cat Fixtures/command.json)"
