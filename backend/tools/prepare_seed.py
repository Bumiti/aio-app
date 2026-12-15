"""Read the two requested Excel tabs and write a private seed JSON."""
import argparse
from collections import Counter
from datetime import date, datetime
from decimal import Decimal
import json
from pathlib import Path
from uuid import UUID, uuid5

from openpyxl import load_workbook

BOOKS = {"Chi - Bumiti": "bumiti", "Chi - Em bé": "baby"}
CATEGORIES = {
    "Ăn uống bên ngoài": "food",
    "Cà phê – đồ uống": "coffee",
    "Đi lại – xăng xe": "transport",
    "Nhà cửa – hóa đơn": "home",
    "Giải trí – hẹn hò": "leisure",
    "Khác": "other",
    "Sức khỏe – thể thao": "health",
    "Đi chợ – nấu ăn": "groceries",
    "Quà – hiếu hỉ": "gifts",
    "Mua sắm": "shopping",
}
NAMESPACE = UUID("751e71cc-47e4-492e-8dd2-7b1239cc6251")
HEADERS = ("Ngày", "Thứ", "Nội dung", "Số tiền (k)", "Nhóm", "Chi chung?", "Ghi chú")


def convert(workbook):
    rows = []
    duplicates = Counter()
    for tab, book in BOOKS.items():
        worksheet = workbook[tab]
        header = next(worksheet.iter_rows(min_row=2, max_row=2, max_col=7, values_only=True))
        if header != HEADERS:
            raise ValueError(f"{tab}: unexpected header on row 2.")
        for index, cells in enumerate(worksheet.iter_rows(min_row=3, max_col=7, values_only=True), 3):
            actual, _, title, thousands, label, shared, note = cells
            if all(value in (None, "") for value in (actual, title, thousands, note)):
                continue
            try:
                if isinstance(actual, datetime):
                    actual = actual.date()
                if not isinstance(actual, date) or not 2000 <= actual.year <= 2100:
                    raise ValueError("invalid date")
                if not isinstance(title, str) or not 0 < len(title.strip()) <= 120:
                    raise ValueError("invalid title")
                if not isinstance(thousands, (float, int)) or isinstance(thousands, bool):
                    raise ValueError("invalid numeric amount")
                amount = Decimal(str(thousands)) * 1000
                if not 0 < amount <= 9_999_999_999 or amount != amount.to_integral_value():
                    raise ValueError("amount is outside the supported range or has fractional dong")
                if shared not in (None, "", "✓", True, False):
                    raise ValueError("unrecognized shared-expense flag")
                if note is not None and (not isinstance(note, str) or len(note.strip()) > 500):
                    raise ValueError("invalid note")
                if label not in CATEGORIES:
                    raise ValueError("unmapped category")
            except ValueError as error:
                raise ValueError(f"{tab}, row {index}: {error}") from None
            entry = {
                "date": actual.isoformat(),
                "title": title.strip(),
                "amountVnd": int(amount),
                "category": CATEGORIES[label],
                "book": book,
                "shared": shared in ("✓", True),
                "note": note.strip() if note else "",
            }
            identity = json.dumps(entry, ensure_ascii=False, sort_keys=True)
            duplicates[identity] += 1
            rows.append({"id": str(uuid5(NAMESPACE, f"{identity}#{duplicates[identity]}")), **entry})
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workbook", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    workbook = load_workbook(args.workbook, data_only=True, read_only=True)
    try:
        expenses = convert(workbook)
    finally:
        workbook.close()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with args.output.open("x", encoding="utf-8", newline="\n") as output:
        json.dump(expenses, output, ensure_ascii=False, indent=2)
        output.write("\n")
    for book in BOOKS.values():
        selections = [row for row in expenses if row["book"] == book]
        total = sum(row["amountVnd"] for row in selections)
        print(f"{book}: {len(selections)} expenses, {total:,} VND")


if __name__ == "__main__":
    main()
