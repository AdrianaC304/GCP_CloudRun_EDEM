# 🕵️ Find the impostor


**Everyone gets a card from the teacher. Don't show it to anyone.**
- 🙂 *Honest:* deploy your `clean_row()` as it is.
- 🕵️ *Impostor:* before deploying, edit your `clean_row()` to do what your card says. Change as little as possible: with a normal row your endpoint must answer **exactly like everyone else's**.

1. ❌ **Don't look at other people's code** (the *Source* tab in the console, or downloading their function). You only know what an endpoint **answers**.
2. ❌ **No redeploys once the investigation starts.** (Cloud Run keeps a revision history... so cheating would leave a trace.)
3. ✅ You can send as many requests as you want, to anyone.
4. 🤫 Impostors: act normal. If someone asks, your function is perfect.

## 0. Get ready

Go into this folder. The commands below use files from here (`clean_row_http/`, `test_all.sh`), so they only work if you run them from `02_Impostor`. Your terminal is in `01_Laboratory` from the lab, so:

```bash
cd ../02_Impostor
```

Load the lab variables. You need `$STUDENT` (your name, used to name your endpoint) and `$REGION`. If you open a new terminal, run it again:

```bash
source ../01_Laboratory/setup/00_env.sh
```

The function is in `clean_row_http/main.py`:

```
row (JSON) ──▶ clean_row(row) ──┬── return {clean row} ──▶  {"country":"ES", ...}
                                └── return None        ──▶  {"dropped": true}
```

⚠️ `clean_row()` must always **`return`** something.

**Before deploying:** complete the `TODO` in `clean_row_http/main.py`: replace `clean_row()` with **your own** version from Challenge 1 of the laboratory (`01_Laboratory/function/on_upload/main.py`). Your endpoint will be as good as your Challenge 1... so make sure your tests pass!

## 1. Deploy

```bash
gcloud functions deploy clean-row-$STUDENT \
  --gen2 \
  --region=$REGION \
  --runtime=python312 \
  --source=clean_row_http \
  --entry-point=clean \
  --trigger-http \
  --allow-unauthenticated \
  --memory=256Mi
```

💡 `--trigger-http` means "run when an HTTP request arrives" (in the laboratory, step 2.1, it was a file arriving in the bucket). `--allow-unauthenticated` lets anyone with the URL call it, so your classmates can test it.

Get your URL:

```bash
gcloud functions describe clean-row-$STUDENT --region=$REGION --format='value(url)'
```

## 2. Test your own endpoint

Replace `<YOUR_URL>` with the URL from the previous step:

```bash
curl -X POST <YOUR_URL> \
  -H "Content-Type: application/json" \
  -d '{"order_id":"A1","order_date":"2026-11-05","country":" es","product":"USB-C Hub","quantity":"2","unit_price":"39.9"}'
```

- `-X POST`: send data (not just ask for a page).
- `-H "Content-Type: application/json"`: what I send you is JSON.
- `-d '...'`: the data: one **dirty** row (country `" es"`, numbers as text).

Expected answer: the country becomes `"ES"` and the numbers become numbers:

<p align="center"><img src="docs/expected_answer.png" alt="Expected answer: country ES, quantity 2 and unit_price 39.9 as numbers" width="650"></p>

```json
{"country":"ES","order_date":"2026-11-05","order_id":"A1","product":"USB-C Hub","quantity":2,"unit_price":39.9}
```

## 3. Find everyone's endpoints

Everybody is in the same project, so you can list all of them:

```bash
gcloud functions list --regions=$REGION --filter="name~clean-row-" --format="table(name.basename(), url)"
```

Pick one classmate from the list and call their endpoint **by hand**: same `curl` as in step 2, but with **their** URL:

```bash
curl -X POST <CLASSMATE_URL> \
  -H "Content-Type: application/json" \
  -d '{"order_id":"A1","order_date":"2026-11-05","country":" es","product":"USB-C Hub","quantity":"2","unit_price":"39.9"}'
```

Does it answer the same as yours? 🤔

## 4. Investigate 🔍

Sending one row to 20 endpoints by hand is slow. This script sends **the same row to all of them** and prints every answer, one per line:

```bash
bash test_all.sh '{"order_id":"A1","order_date":"2026-11-05","country":"ES","product":"USB-C Hub","quantity":"2","unit_price":"39.9"}'
```

With a normal row like this one, **everyone answers the same**: the impostors only fail on **some** rows. You must design the rows that make them fail.

💡 **Hints:**
- Go back to the 4 rules of Challenge 1 (laboratory). Each rule is a possible trap: build one row that tests **exactly one** rule.
- Look at the answer **and** at the HTTP code: `[HTTP 200]` is OK; `[HTTP 500]` means the function crashed.
- If one endpoint answers differently from the majority with the same row, it is a suspect. Write down which row exposed it: you will need it as **evidence**.
- Every endpoint logs what it receives and answers (`IN: ... OUT: ...`): look at yours in **Cloud Logging** to see what the others are sending you. Who is investigating you?

## 5. Vote

Each person says who they think the impostors are **and the row that proves it**. A vote without evidence doesn't count.

## 6. Cleanup

```bash
gcloud functions delete clean-row-$STUDENT --region=$REGION --quiet
```
