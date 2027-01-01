"""Groups llvm-cov JSON line coverage by architectural boundary."""
import json, sys
boundaries = [
    ("App shell (AppKit)", ["RingStatsApp.swift", "LoginItem.swift"]),
    ("Views (SwiftUI)", ["/Views/"]),
    ("View model", ["AppViewModel.swift", "MenuBarValue.swift", "ExampleSnapshot.swift"]),
    ("Background and alerts", ["/Background/", "BackgroundPolicies.swift"]),
    ("Shortcuts", ["/Shortcuts/"]),
    ("Provider boundary", ["HealthProvider.swift", "OuraProvider.swift", "ProviderRegistry.swift"]),
    ("Oura API", ["OuraAPI.swift", "OuraModels.swift"]),
    ("OAuth", ["OAuthClient.swift"]),
    ("Callback listener", ["CallbackServer.swift"]),
    ("Keychain", ["KeychainCredentialStore.swift"]),
    ("Models", ["Models.swift", "Networking.swift", "AppTheme.swift"]),
    ("Diagnostics", ["Diagnostics.swift", "DiagnosticsReport.swift"]),
]
totals = {name: [0, 0] for name, _ in boundaries}
for entry in json.load(sys.stdin)["data"][0]["files"]:
    path = entry["filename"]
    lines = entry["summary"]["lines"]
    for name, needles in boundaries:
        if any(needle in path for needle in needles):
            totals[name][0] += lines["covered"]
            totals[name][1] += lines["count"]
            break
    else:
        # A new file must not drop out of the report unnoticed.
        if "/Sources/" in path:
            print(f"Not in any boundary: {path.split('/Sources/')[1]}", file=sys.stderr)
print("Boundary".ljust(22), "Lines".rjust(7), "Covered".rjust(8))
for name, _ in boundaries:
    covered, count = totals[name]
    percent = 100 * covered / count if count else 0
    print(f"{name:<22} {count:>7} {percent:>7.1f}%")
