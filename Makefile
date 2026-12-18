# System-wide install for packagers (PKGBUILD, .deb, .rpm …):
#   make && make install PREFIX=/usr DESTDIR="$pkgdir"
# For a per-user install without root use ./install.sh instead.
PREFIX  ?= /usr/local
BINDIR  ?= $(PREFIX)/bin
DATADIR ?= $(PREFIX)/share
NAME    := dolphin-photo-peek
THUMBNAILER ?= 1

all:
ifeq ($(THUMBNAILER),1)
	$(MAKE) -C thumbnailer
endif

install:
	install -Dm755 src/$(NAME)        "$(DESTDIR)$(BINDIR)/$(NAME)"
	install -Dm755 src/$(NAME)-setup  "$(DESTDIR)$(BINDIR)/$(NAME)-setup"
	install -Dm644 src/qml/main.qml    "$(DESTDIR)$(DATADIR)/$(NAME)/qml/main.qml"
	install -Dm644 src/qml/MapView.qml "$(DESTDIR)$(DATADIR)/$(NAME)/qml/MapView.qml"
	sed 's|@BINDIR@|$(BINDIR)|' data/$(NAME).desktop        > "$(NAME).desktop.tmp"
	install -Dm644 "$(NAME).desktop.tmp" "$(DESTDIR)$(DATADIR)/kio/servicemenus/$(NAME).desktop"
	sed 's|@BINDIR@|$(BINDIR)|' data/$(NAME)-viewer.desktop > "$(NAME)-viewer.desktop.tmp"
	install -Dm644 "$(NAME)-viewer.desktop.tmp" "$(DESTDIR)$(DATADIR)/applications/$(NAME)-viewer.desktop"
	rm -f "$(NAME).desktop.tmp" "$(NAME)-viewer.desktop.tmp"
	install -Dm644 LICENSE   "$(DESTDIR)$(DATADIR)/licenses/$(NAME)/LICENSE"
	install -Dm644 README.md "$(DESTDIR)$(DATADIR)/doc/$(NAME)/README.md"
ifeq ($(THUMBNAILER),1)
	$(MAKE) -C thumbnailer install DESTDIR="$(DESTDIR)"
endif

clean:
	$(MAKE) -C thumbnailer clean

.PHONY: all install clean
