#include "PlexJson.h"

#include <QDebug>

QJsonDocument parsePlexJson(const QByteArray &rawData,
                            QJsonParseError *parseError,
                            const QString &logContext) {
    QJsonParseError localError;
    QJsonDocument doc = QJsonDocument::fromJson(rawData, &localError);
    if (localError.error == QJsonParseError::IllegalUTF8String) {
        qWarning() << "[PlexJson] Sanitizing invalid UTF-8 bytes in JSON response for"
                   << (logContext.isEmpty() ? QStringLiteral("(unknown)") : logContext)
                   << "at offset:" << localError.offset;
        const QByteArray sanitized = QString::fromUtf8(rawData).toUtf8();
        doc = QJsonDocument::fromJson(sanitized, &localError);
    }
    if (parseError) {
        *parseError = localError;
    }
    return doc;
}
