cask "switchmate" do
  version "0.1.1"
  sha256 "3359a512f7e1b9d96d639c5e1bf08e3984f14b5e74bcf55b57f4527737c85bcb"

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
