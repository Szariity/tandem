import Foundation

/// Category suggestion from payee keywords — no AI (03-finance.md §5, seed map §10.4).
public enum TDSuggest {
    /// keyword → category id suffix under `TDDemo.ns`
    public static let keywordMap: [(String, String)] = [
        ("checkers", "groceries"), ("pick n pay", "groceries"), ("pnp", "groceries"),
        ("woolworths", "groceries"), ("woolies", "groceries"), ("spar", "groceries"),
        ("shoprite", "groceries"), ("food lovers", "groceries"),
        ("uber eats", "eatingout"), ("mr d", "eatingout"), ("kfc", "eatingout"),
        ("mcdonalds", "eatingout"), ("nandos", "eatingout"), ("nando's", "eatingout"),
        ("steers", "eatingout"), ("restaurant", "eatingout"), ("coffee", "eatingout"),
        ("vida", "eatingout"), ("ster kinekor", "entertainment"), ("steam", "entertainment"),
        ("engen", "transport"), ("shell", "transport"), ("bp", "transport"),
        ("sasol", "transport"), ("caltex", "transport"), ("uber", "transport"),
        ("bolt", "transport"), ("petrol", "transport"), ("fuel", "transport"),
        ("netflix", "subscriptions"), ("spotify", "subscriptions"), ("showmax", "subscriptions"),
        ("youtube", "subscriptions"), ("apple", "subscriptions"), ("disney", "subscriptions"),
        ("icloud", "subscriptions"),
        ("eskom", "electricity"), ("prepaid", "electricity"), ("electricity", "electricity"),
        ("vodacom", "internet"), ("mtn", "internet"), ("telkom", "internet"),
        ("cell c", "internet"), ("rain", "internet"), ("fibre", "internet"),
        ("afrihost", "internet"),
        ("dischem", "health"), ("dis-chem", "health"), ("clicks", "health"),
        ("pharmacy", "health"), ("doctor", "health"), ("dentist", "health"),
        ("takealot", "household"), ("builders", "household"), ("makro", "household"),
    ]

    /// Suggested expense-category id for a payee string; longest keyword wins.
    public static func expenseCategory(for payee: String) -> String? {
        let p = payee.lowercased()
        var best: (len: Int, id: String)? = nil
        for (kw, cat) in keywordMap where p.contains(kw) {
            if best == nil || kw.count > best!.len { best = (kw.count, cat) }
        }
        return best.map { TDDemo.ns + ".cat." + $0.id }
    }
}
