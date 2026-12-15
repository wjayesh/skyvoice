.PHONY: build chk tst
build:
	./build.sh
chk:
	bash -n build.sh
	plutil -lint Sources/Info.plist
	clang++ -std=c++17 -Wall -Werror -fobjc-arc -fsyntax-only Sources/Main.mm
	clang++ -std=c++17 -Wall -Werror -fobjc-arc -fsyntax-only Tests/events.mm Tests/surface.mm
tst: build
	clang++ -std=c++17 -Wall -Werror Tests/turn.cpp -o .build/turn
	.build/turn
	python3 -B Tests/worker.py
	codesign --verify --strict .build/Skyvoice.app
