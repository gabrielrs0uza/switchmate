cask "switchmate" do
  version "0.1.2"
  sha256 "d19dfdb2fa2ce7498b3843cfde731d63b775e8e8c76885841e3a6ffa49444a25"

  url "https://github.com/gabrielrs0uza/switchmate/releases/download/v#{version}/SwitchMate-#{version}.dmg"
  name "SwitchMate"
  desc "Fast macOS window switcher with live previews, app search, trackpad gestures, haptics, and CLI"
  homepage "https://github.com/gabrielrs0uza/switchmate"

  auto_updates true
  depends_on macos: ">= :ventura"

  app "SwitchMate.app"
  binary "#{appdir}/SwitchMate.app/Contents/MacOS/SwitchMate", target: "switchmate"

  zap trash: [
    "~/Library/Application Support/SwitchMate",
    "~/Library/Caches/dev.gabrielrsouza.SwitchMate",
    "~/Library/HTTPStorages/dev.gabrielrsouza.SwitchMate",
    "~/Library/Preferences/dev.gabrielrsouza.SwitchMate.plist",
    "~/Library/Saved Application State/dev.gabrielrsouza.SwitchMate.savedState",
  ]
end
