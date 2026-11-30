cask "clipsie" do
  arch arm: "arm64", intel: "x86_64"

  version "0.8.0"
  sha256 arm:   "a5ea55c9c4704ec4150c3affbf70f41507ae395525141e2877ad6662f181b00b",
         intel: "b1f9d48cc538c27d407f556b38498d641857e45e5581ba31c54174fd179b046d"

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
