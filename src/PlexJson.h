#pragma once

#include <QByteArray>
#include <QJsonDocument>
#include <QJsonParseError>
#include <QString>

// Parses JSON from Plex endpoints, replacing invalid UTF-8 bytes with U+FFFD
// instead of failing the whole payload when metadata contains malformed bytes.
QJsonDocument parsePlexJson(const QByteArray &rawData,
                            QJsonParseError *parseError = nullptr,
                            const QString &logContext = QString());
