cask "pulse" do
  version "0.1.1"
  sha256 "db59b6aab48d7ee6fb6c8e096468d1bdd8d228c54b50399575f64505275bd850"

  depends_on arch: :arm64
  depends_on macos: ">= :sonoma"

  url "https://cdn.tame.gg/pulse/#{version}/#{sha256}/Pulse.zip"
  auto_updates true
  name "Pulse"
  desc "Apple Silicon menu bar system monitor and thermal control"
  homepage "https://github.com/tame-gg/pulse"

  livecheck do
    url "https://github.com/tame-gg/pulse"
    strategy :github_latest
  end

  app "Pulse.app"

  zap trash: [
    "~/Library/Preferences/gg.tame.pulse.plist",
    "~/Library/Application Support/Pulse",
  ]
end
