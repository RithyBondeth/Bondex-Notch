cask "bondex-notch" do
  version "1.3.0"
  sha256 "1a95b8e9f57d144370c5ac63189cfc55b2153f767c44e45ee699088f26fcac82"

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
