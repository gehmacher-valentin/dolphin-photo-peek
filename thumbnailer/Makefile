# Fast DNG thumbnailer for KIO/Dolphin – builds without CMake.
#   make                       build dngpreview.so
#   make install               install into Qt's plugin dir (needs root), honours DESTDIR
#   make install PLUGINDIR=~/.local/lib/qt6/plugins/kf6/thumbcreator   (per user, see README)
QT_LIBDIR   := $(shell pkg-config --variable=libdir Qt6Core)
QT_LIBEXEC  := $(shell pkg-config --variable=libexecdir Qt6Core)
QT_BINDIR   := $(shell pkg-config --variable=bindir Qt6Core)
MOC         ?= $(firstword $(wildcard $(QT_LIBEXEC)/moc $(QT_BINDIR)/moc) $(shell command -v moc-qt6))
KF6_INCLUDE ?= /usr/include/KF6
PLUGINDIR   ?= $(QT_LIBDIR)/qt6/plugins/kf6/thumbcreator

INCLUDES := -I$(KF6_INCLUDE)/KIOGui -I$(KF6_INCLUDE)/KIO -I$(KF6_INCLUDE)/KIOCore \
            -I$(KF6_INCLUDE)/KCoreAddons -I$(KF6_INCLUDE)/KService
CXXFLAGS ?= -O2
CXXFLAGS += -fPIC -std=c++20 -Wno-deprecated-declarations $(INCLUDES) $(shell pkg-config --cflags Qt6Gui libraw_r)
LIBS     := $(shell pkg-config --libs Qt6Gui libraw_r) -lKF6KIOGui -lKF6KIOCore -lKF6CoreAddons

all: dngpreview.so

# moc needs the include paths, otherwise K_PLUGIN_CLASS_WITH_JSON does not expand
# and the plugin ends up without metadata (KIO then silently ignores it)
dngpreview.moc: dngpreview.cpp dngpreview.json
	$(MOC) $(INCLUDES) $(shell pkg-config --cflags-only-I Qt6Gui) $< -o $@

dngpreview.so: dngpreview.cpp dngpreview.moc
	$(CXX) $(CXXFLAGS) $(LDFLAGS) -shared $< -o $@ $(LIBS)

install: dngpreview.so
	install -Dm755 dngpreview.so "$(DESTDIR)$(PLUGINDIR)/dngpreview.so"

uninstall:
	rm -f "$(DESTDIR)$(PLUGINDIR)/dngpreview.so"

clean:
	rm -f dngpreview.so dngpreview.moc

.PHONY: all install uninstall clean
