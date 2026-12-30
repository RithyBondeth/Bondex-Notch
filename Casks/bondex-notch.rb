cask "bondex-notch" do
  version "1.2.1"
  sha256 "714890d5d216951e1d7af7f517c1ec295698b8678cd219e92abcb4400427e3c7"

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
