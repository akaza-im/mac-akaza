OUTDIR = out
INSTALL_DIR = $(HOME)/Library/Input Methods
LSREGISTER = /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
PLISTBUDDY = /usr/libexec/PlistBuddy

# VARIANT=release: 配布版 (Akaza.app)。release workflow が使う。
# VARIANT=dev:     開発ビルド (AkazaDev.app)。make install が使う。
#   配布版と同時にインストールしても衝突しないよう、bundle ID・入力モード ID・接続名を
#   AkazaDev に差し替え、表示名を "Akaza Dev" にする。学習データも別ディレクトリを使う
#   (BuildInfo.swift 参照)。
VARIANT ?= release
ifeq ($(VARIANT),dev)
APP_NAME = AkazaDev
else
APP_NAME = Akaza
endif
APP = $(OUTDIR)/$(APP_NAME).app
PLIST = $(APP)/Contents/Info.plist

# CFBundleShortVersionString に入れる。release workflow はタグ名を渡す。
VERSION ?= $(shell git describe --tags --always --dirty 2>/dev/null || echo unknown)
# CFBundleVersion は数字とドットだけにする (v2026.1219.0-3-gabc → 2026.1219.0)
BUNDLE_VERSION = $(shell echo "$(VERSION)" | sed -E 's/^v//; s/-.*//')
MODEL_VERSION = v2027.101.1
MODEL_DIR = $(OUTDIR)/model/$(MODEL_VERSION)
MODEL_TARBALL = $(MODEL_DIR)/akaza-default-model.tar.gz

.PHONY: all build build-universal bundle install uninstall clean download-model

all: build

build:
	swift build -c release
	cargo build --release

build-universal:
	swift build -c release --arch arm64
	swift build -c release --arch x86_64
	lipo -create \
		.build/arm64-apple-macosx/release/AkazaIME \
		.build/x86_64-apple-macosx/release/AkazaIME \
		-output .build/release/AkazaIME
	rustup target add aarch64-apple-darwin x86_64-apple-darwin
	cargo build --release --target aarch64-apple-darwin
	cargo build --release --target x86_64-apple-darwin
	lipo -create \
		target/aarch64-apple-darwin/release/akaza-server \
		target/x86_64-apple-darwin/release/akaza-server \
		-output target/release/akaza-server

download-model:
	@if [ ! -f "$(MODEL_DIR)/akaza-default-model/unigram.model" ]; then \
		echo "Downloading akaza-default-model $(MODEL_VERSION)..."; \
		mkdir -p $(MODEL_DIR); \
		gh release download $(MODEL_VERSION) \
			--repo akaza-im/akaza \
			--pattern "akaza-default-model.tar.gz" \
			--dir $(MODEL_DIR) --clobber; \
		tar xzf $(MODEL_TARBALL) -C $(MODEL_DIR); \
	else \
		echo "Model already downloaded."; \
	fi

# .app バンドルを out/ に組み立てる（ビルド済みバイナリを使用）
bundle: download-model
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS
	mkdir -p $(APP)/Contents/Resources/model
	cp Info.plist $(APP)/Contents/
	cp .build/release/AkazaIME $(APP)/Contents/MacOS/
	cp target/release/akaza-server $(APP)/Contents/MacOS/
	cp -r resources/* $(APP)/Contents/Resources/
	cp $(MODEL_DIR)/akaza-default-model/*.model $(APP)/Contents/Resources/model/
	cp $(MODEL_DIR)/akaza-default-model/SKK-JISYO.* $(APP)/Contents/Resources/model/
ifeq ($(VARIANT),dev)
	sed -i '' 's/inputmethod\.Japanese\.Akaza/inputmethod.Japanese.AkazaDev/g' \
		$(PLIST) $(APP)/Contents/Resources/*.lproj/InfoPlist.strings
	sed -i '' 's/= "Akaza/= "Akaza Dev/' $(APP)/Contents/Resources/*.lproj/InfoPlist.strings
	$(PLISTBUDDY) -c "Set :CFBundleName Akaza Dev" -c "Set :CFBundleDisplayName Akaza Dev" $(PLIST)
	# 配布版はテンプレート画像 (akaza-menu.tiff) をメニューバーの色で単色に描くが、
	# 開発ビルドは黄色のアイコン (akaza.tiff) をカラーのまま表示して配布版と見分けられるようにする。
	# TIS は入力モードごとの TISIconIsTemplate を見る
	for kv in "TISIconIsTemplate=false" "tsInputModeMenuIconFileKey=akaza.tiff" \
		"tsInputModeAlternateMenuIconFileKey=akaza.tiff" "tsInputModePaletteIconFileKey=akaza.tiff"; do \
		$(PLISTBUDDY) -c "Set :ComponentInputModeDict:tsInputModeListKey:com.github.tokuhirom.inputmethod.Japanese.AkazaDev.Japanese:$${kv%%=*} $${kv#*=}" $(PLIST) || exit 1; \
	done
	# アイコンも背景を黄色にして配布版と見分けられるようにする (アプリアイコンには DEV の帯も付ける)
	swift scripts/make-dev-icon.swift resources/akaza.tiff $(APP)/Contents/Resources/akaza.tiff
	rm -rf $(OUTDIR)/AkazaDev.iconset && mkdir -p $(OUTDIR)/AkazaDev.iconset
	swift scripts/make-dev-icon.swift resources/akaza.png $(OUTDIR)/AkazaDev.iconset/icon_512x512.png --banner
	cp $(OUTDIR)/AkazaDev.iconset/icon_512x512.png $(APP)/Contents/Resources/akaza.png
	iconutil -c icns $(OUTDIR)/AkazaDev.iconset -o $(APP)/Contents/Resources/akaza.icns
	rm -rf $(OUTDIR)/AkazaDev.iconset
endif
	for kv in "CFBundleShortVersionString=$(VERSION)" "CFBundleVersion=$(BUNDLE_VERSION)" "AkazaBuildVariant=$(VARIANT)"; do \
		key=$${kv%%=*}; val=$${kv#*=}; \
		$(PLISTBUDDY) -c "Delete :$$key" $(PLIST) 2>/dev/null || true; \
		$(PLISTBUDDY) -c "Add :$$key string $$val" $(PLIST); \
	done
	codesign --force --deep --sign - $(APP)

# 開発ビルドを ~/Library/Input Methods/AkazaDev.app としてインストールする。
# 配布版 (Akaza.app) とは別の入力ソース「Akaza Dev」として並べて使える。
install: build
	$(MAKE) bundle VARIANT=dev
	rm -rf "$(INSTALL_DIR)/AkazaDev.app"
	# out/ に .app を残すと LaunchServices に登録され、入力メニューに同じ入力モードが
	# 二重表示される原因になるため、コピーではなく移動して登録も解除しておく
	mv $(OUTDIR)/AkazaDev.app "$(INSTALL_DIR)/"
	$(LSREGISTER) -u "$(CURDIR)/$(OUTDIR)/AkazaDev.app" 2>/dev/null || true
	$(LSREGISTER) -f "$(INSTALL_DIR)/AkazaDev.app"
	@# 配布版は Developer ID で署名されている。ad-hoc 署名の Akaza.app は旧方式の make install で入れたもの
	@if [ -d "$(INSTALL_DIR)/Akaza.app" ] && \
		codesign -dv "$(INSTALL_DIR)/Akaza.app" 2>&1 | grep -q '^Signature=adhoc'; then \
		echo ""; \
		echo "NOTE: $(INSTALL_DIR)/Akaza.app は ad-hoc 署名で、旧方式の make install で入れた開発ビルドと思われます。"; \
		echo "      配布版で置き換えるか、不要なら削除してください。"; \
	fi

uninstall:
	rm -rf "$(INSTALL_DIR)/AkazaDev.app"
	$(LSREGISTER) -u "$(INSTALL_DIR)/AkazaDev.app" 2>/dev/null || true

clean:
	rm -rf .build/ $(OUTDIR)/ target/
