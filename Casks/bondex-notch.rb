cask "bondex-notch" do
  version "1.4.0"
  sha256 "c23e7061c23a75a44bed7e4f2e413ffe29efc662861d557333ed3b3e8b3d5906"

  url "https://github.com/RithyBondeth/Bondex-Notch/releases/download/v#{version}/Bondex.Notch.dmg"
  name "Bondex Notch"
  desc "Dynamic Island-style live notch surface for macOS"
  homepage "https://github.com/RithyBondeth/Bondex-Notch"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on macos: ">= :sonoma"

  app "Bondex Notch.app"

  zap trash: [
    "~/.bondex-notch",
    "~/Library/Application Support/com.bondex.notch",
    "~/Library/Caches/com.bondex.notch",
    "~/Library/Preferences/com.bondex.notch.plist",
  ]
end
