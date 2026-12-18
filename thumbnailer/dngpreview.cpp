// SPDX-License-Identifier: GPL-3.0-or-later
//
// Fast DNG thumbnailer for Dolphin / KIO.
//
// KDE's generic image thumbnailer claims image/x-adobe-dng and decodes the *full* raw
// file for every thumbnail (~1 s CPU and the whole 15–50 MB file read, per image –
// painful on network drives). This plugin reads the JPEG preview that is embedded in
// almost every DNG instead (a few milliseconds) and rotates it according to the EXIF
// orientation. Files without a usable preview fall back to normal decoding.

#include <KIO/ThumbnailCreator>
#include <KPluginFactory>
#include <QFile>
#include <QImage>
#include <QImageReader>
#include <QTransform>
#include <libraw/libraw.h>

class DngPreview : public KIO::ThumbnailCreator
{
    Q_OBJECT
public:
    DngPreview(QObject *parent, const QVariantList &args) : KIO::ThumbnailCreator(parent, args) {}

    KIO::ThumbnailResult create(const KIO::ThumbnailRequest &request) override
    {
        const QString path = request.url().toLocalFile();
        if (path.isEmpty())
            return KIO::ThumbnailResult::fail();

        QImage image = embeddedPreview(path);
        if (image.isNull()) {
            // no usable embedded preview → decode the raw file as before
            QImageReader reader(path);
            reader.setAutoTransform(true);
            image = reader.read();
        }
        if (image.isNull())
            return KIO::ThumbnailResult::fail();

        const QSize target = request.targetSize();
        if (image.width() > target.width() || image.height() > target.height())
            image = image.scaled(target, Qt::KeepAspectRatio, Qt::SmoothTransformation);
        return KIO::ThumbnailResult::pass(image);
    }

private:
    static QImage embeddedPreview(const QString &path)
    {
        LibRaw raw;
        if (raw.open_file(QFile::encodeName(path).constData()) != LIBRAW_SUCCESS)
            return {};

        // pick the largest embedded preview
        const libraw_thumbnail_list_t &list = raw.imgdata.thumbs_list;
        int best = -1, bestWidth = 0;
        for (int i = 0; i < list.thumbcount; ++i) {
            if (list.thumblist[i].twidth > bestWidth) {
                bestWidth = list.thumblist[i].twidth;
                best = i;
            }
        }
        if (best < 0 || bestWidth < 256 || raw.unpack_thumb_ex(best) != LIBRAW_SUCCESS)
            return {};

        const libraw_thumbnail_t &t = raw.imgdata.thumbnail;
        QImage image;
        if (t.tformat == LIBRAW_THUMBNAIL_JPEG) {
            image.loadFromData(reinterpret_cast<const uchar *>(t.thumb), t.tlength, "JPEG");
        } else if (t.tformat == LIBRAW_THUMBNAIL_BITMAP && t.tcolors == 3) {
            image = QImage(reinterpret_cast<const uchar *>(t.thumb), t.twidth, t.theight,
                           t.twidth * 3, QImage::Format_RGB888).copy();
        }
        if (image.isNull())
            return {};

        // LibRaw flip: 3 = 180°, 5 = 90° counter-clockwise, 6 = 90° clockwise
        int angle = 0;
        switch (raw.imgdata.sizes.flip) {
        case 3: angle = 180; break;
        case 5: angle = 270; break;
        case 6: angle = 90; break;
        }
        if (angle)
            image = image.transformed(QTransform().rotate(angle));
        return image;
    }
};

K_PLUGIN_CLASS_WITH_JSON(DngPreview, "dngpreview.json")

#include "dngpreview.moc"
