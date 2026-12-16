"""
clean-row - Cloud Run function (HTTP)

The same clean_row() as the on_upload function, but published as an HTTP
endpoint: you send ONE row as JSON and it answers with the clean row,
or {"dropped": true} if the row must be discarded.

  curl -X POST <URL> -H "Content-Type: application/json" \
    -d '{"order_id":"A1","order_date":"2026-11-05","country":" es","product":"USB-C Hub","quantity":"2","unit_price":"39.9"}'
"""
import datetime

import functions_framework


def clean_row(row: dict) -> dict | None:
    """Return a clean row, or None to drop it.

    ------------------------------------------------------------------
    TODO: replace this function with YOUR clean_row() from Challenge 1
    (01_Laboratory/function/on_upload/main.py).

    Right now it only converts types: it does NOT apply the 4 rules,
    and a number like "abc" makes it crash.
    ------------------------------------------------------------------
    """
    return {
        "order_id": row["order_id"],
        "order_date": row["order_date"],
        "country": row["country"],
        "product": row["product"],
        "quantity": int(row["quantity"]),
        "unit_price": float(row["unit_price"]),
    }


@functions_framework.http
def clean(request):
    row = request.get_json(silent=True) or {}   # the row sent in the request body
    result = clean_row(row)
    print(f"IN: {row}  OUT: {result}")          # visible in Cloud Logging
    if result is None:
        return {"dropped": True}
    return result
