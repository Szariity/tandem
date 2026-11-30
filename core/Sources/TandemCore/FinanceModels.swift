import Foundation

/// Color keys map to the token palette in the app layer.
public struct TDAccount: Equatable, Identifiable {
    public var id: String
    public var name: String
    public var type: String          // cash | cheque | savings | credit_card | other
    public var openingMinor: Int64
    public var icon: String          // SF Symbol name
    public var colorKey: String
    public var isDefault: Bool
    public var includeInNet: Bool

    public init(id: String, name: String, type: String, openingMinor: Int64, icon: String, colorKey: String, isDefault: Bool = false, includeInNet: Bool = true) {
        self.id = id; self.name = name; self.type = type
        self.openingMinor = openingMinor; self.icon = icon; self.colorKey = colorKey
        self.isDefault = isDefault; self.includeInNet = includeInNet
    }
}

public enum TDCategoryKind: String, Equatable { case expense, income }

public struct TDCategory: Equatable, Identifiable {
    public var id: String
    public var name: String
    public var kind: TDCategoryKind
    public var icon: String          // SF Symbol name
    public var colorKey: String
    public var sortOrder: Int
    public var isSystem: Bool

    public init(id: String, name: String, kind: TDCategoryKind, icon: String, colorKey: String, sortOrder: Int, isSystem: Bool = false) {
        self.id = id; self.name = name; self.kind = kind
        self.icon = icon; self.colorKey = colorKey; self.sortOrder = sortOrder
        self.isSystem = isSystem
    }
}

public enum TDTxType: String, Equatable, Codable { case expense, income, transfer }

public struct TDTransaction: Equatable, Identifiable {
    public var id: String
    public var type: TDTxType
    public var amountMinor: Int64    // always positive
    public var date: TLocalDate
    public var categoryID: String?   // nil for transfers
    public var accountID: String
    public var toAccountID: String?  // transfers only
    public var payee: String
    public var notes: String
    public var carryNext: Bool       // income only: counts for next month's budget (D21)

    public init(id: String, type: TDTxType, amountMinor: Int64, date: TLocalDate,
                categoryID: String? = nil, accountID: String, toAccountID: String? = nil,
                payee: String = "", notes: String = "", carryNext: Bool = false) {
        self.id = id; self.type = type; self.amountMinor = amountMinor; self.date = date
        self.categoryID = categoryID; self.accountID = accountID; self.toAccountID = toAccountID
        self.payee = payee; self.notes = notes; self.carryNext = carryNext
    }
}

public struct TDBudget: Equatable, Identifiable {
    public var id: String { categoryID + ":" + period }
    public var categoryID: String
    public var period: String        // TYearMonth.periodKey
    public var limitMinor: Int64
    public var repeats: Bool

    public init(categoryID: String, period: String, limitMinor: Int64, repeats: Bool = true) {
        self.categoryID = categoryID; self.period = period
        self.limitMinor = limitMinor; self.repeats = repeats
    }
}

/// A scheduled/upcoming item (posted later; never counted in totals — FIN-6).
public struct TDUpcoming: Equatable, Identifiable {
    public var id: String
    public var name: String
    public var date: TLocalDate
    public var amountMinor: Int64
    public var categoryID: String?
    public var accountID: String
    public var type: TDTxType

    public init(id: String, name: String, date: TLocalDate, amountMinor: Int64, categoryID: String? = nil, accountID: String, type: TDTxType = .expense) {
        self.id = id; self.name = name; self.date = date
        self.amountMinor = amountMinor; self.categoryID = categoryID; self.accountID = accountID
        self.type = type
    }
}
