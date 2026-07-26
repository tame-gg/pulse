cask "pulse" do
  version "0.1.0"
  sha256 "6b3b4b5428872e289e21e5b521b2a8cd1252f3dbdecf503578405017e0f39ce0"

  depends_on arch: :arm64
  depends_on macos: ">= :sonoma"

  url "https://github.com/tame-gg/pulse/releases/download/v#{version}/Pulse-#{version}-arm64.dmg"
  name "Pulse"
  desc "Apple Silicon menu bar system monitor and thermal control"
  homepage "https://github.com/tame-gg/pulse"

  livecheck do
    url :url
    strategy :github_latest
  end

  app "Pulse.app"

  zap trash: [
    "~/Library/Preferences/gg.tame.pulse.plist",
    "~/Library/Application Support/Pulse",
  ]
end
