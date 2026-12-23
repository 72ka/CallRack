#ifndef APPLISTFILTERMODEL_H
#define APPLISTFILTERMODEL_H

#include <QSortFilterProxyModel>

class AppListFilterModel : public QSortFilterProxyModel
{
    Q_OBJECT
public slots:
    Q_INVOKABLE void sortModel();

public:
    explicit AppListFilterModel(QObject *parent = nullptr);
    void setSourceModel(QAbstractItemModel *sourceModel) override;

    Q_INVOKABLE void execute(const QModelIndex i);
    //Q_INVOKABLE void execute(const int i);

    // Diacritics- and case-insensitive filter on the (localized) app name, so
    // "za" matches "Zásilkovna" and "h" matches "Hodiny". Call this instead of
    // setFilterFixedString.
    Q_INVOKABLE void setFilter(const QString &text);

protected:
    bool filterAcceptsRow(int sourceRow, const QModelIndex &sourceParent) const override;

private:
    static QString fold(const QString &s);   // lowercase + strip diacritics
    QString m_needle;                          // already folded
};

#endif // APPLISTFILTERMODEL_H
