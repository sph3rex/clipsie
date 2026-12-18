cask "clipsie" do
  arch arm: "arm64", intel: "x86_64"

  version "0.8.1"
  sha256 arm:   "510773ec313388205f5a9533c31f1828ca19634c7c709a761390c6c5902dc2ef",
         intel: "03f421fc22b8792d5459e638c19efd8cfab3bc477125080cb48e1a83f4dcca3f"

  url "https://github.com/sph3rex/clipsie/releases/download/v#{version}/Clipsie-#{version}-#{arch}.zip"
  name "Clipsie"
  desc "A smart clipboard manager packed with goodies: history with search, tags, JavaScript commands and plugins"
  homepage "https://github.com/sph3rex/clipsie"

  depends_on macos: :ventura

  app "Clipsie.app"
  binary "#{appdir}/Clipsie.app/Contents/MacOS/Clipsie", target: "clipsie"

  postflight_steps do
    run "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "{{appdir}}/Clipsie.app"], must_succeed: false
  end

  uninstall quit: "local.clipsie"

  zap trash: "~/Library/Application Support/Clipsie"
end
