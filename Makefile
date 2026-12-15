.PHONY: build chk tst
build:
	./build.sh
chk:
	bash -n build.sh
	bash -n overlay.sh
	bash -n Tests/mirror.sh
	plutil -lint Sources/Info.plist
	clang++ -std=c++17 -Wall -Werror -fobjc-arc -fsyntax-only Sources/Main.mm
	clang++ -std=c++17 -Wall -Werror -fobjc-arc -fsyntax-only Tests/events.mm Tests/surface.mm Tests/Mirror.mm Tests/playback.mm Sources/Overlay.mm
tst: build
	bash overlay.sh
	clang++ -std=c++17 -Wall -Werror Tests/bubble.cpp -o .build/bubble
	.build/bubble
	clang++ -std=c++17 -O2 -Wall -Werror -fobjc-arc Tests/recognition.mm -framework Cocoa -framework ScreenCaptureKit -framework Vision -framework CoreVideo -framework CoreMedia -framework CoreAudio -framework AVFoundation -o .build/recognition
	.build/recognition
	clang++ -std=c++17 -O2 -Wall -Werror -fobjc-arc Tests/displays.mm -framework Cocoa -framework ScreenCaptureKit -framework Vision -framework CoreVideo -framework CoreMedia -framework CoreAudio -framework AVFoundation -o .build/displays
	.build/displays
	clang++ -std=c++17 -O2 -Wall -Werror -fobjc-arc Tests/talk.mm -framework Cocoa -framework Vision -o .build/talk-check
	.build/talk-check
	clang++ -std=c++17 -Wall -Werror Tests/turn.cpp -o .build/turn
	.build/turn
	python3 -B Tests/worker.py
	bash Tests/mirror.sh --check-playback
	codesign --verify --strict .build/Skyvoice.app
