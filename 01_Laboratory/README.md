# Cloud Run Laboratory [![Google Cloud](https://img.shields.io/badge/-Google%20Cloud-4285F4?logo=googlecloud&logoColor=white&labelColor=174EA6)](https://cloud.google.com/run)

Hands-on lab for the **Cloud Run & Cloud Run Functions** session.
You will build a complete **ingest → transform → visualize** pipeline with the three flavours of Cloud Run. Along the way you will hit **6 challenges** 🧩: each one appears right at the step where you need it, and you must solve it before moving on.

- Professor: [Adriana Campos](https://github.com/AdrianaC304)

![Architecture](docs/architecture.png)

| # | Component | What it does |
|---|---|---|
| 1 | **Ingest** · Cloud Run function `on-upload` | When a CSV lands in `landing-bucket`, Eventarc triggers the function, which cleans the rows and loads them into `lab_<your name>.orders_raw` (BigQuery). |
| 2 | **Transform** · Cloud Run job `daily-kpis` | Reads `orders_raw` and computes sales per day, country and product into `lab_<your name>.daily_kpis`. Runs with **3 tasks in parallel**; each task processes its own countries, chosen with `CLOUD_RUN_TASK_INDEX`. |
| 3 | **Visualize** · Cloud Run service `sales-dashboard` | Streamlit dashboard that reads `daily_kpis`. The **Refresh** button executes the job. |
| 4 | **Cloud Scheduler** | Executes the job every night at 02:00. |
| 5 | **Artifact Registry** | Stores the images built by `gcloud run deploy --source`. |
| 6 | **Cloud Logging** | Logs from the function, from each job task and from the service. |


<a id="lab-nav"></a>

| [0 · Start](#0-before-you-start) | [1 · Prepare](#1-prepare-the-project) | [2 · Function](#2-ingest-the-function) | [3 · Job](#3-transform-job) | [4 · Dashboard](#4-visualize-the-dashboard) | [5 · Scheduler](#5-scheduler) | [6 · Questions](#6-questions-to-think-about) | [7 · Clean-up](#7-clean-up-dont-skip-it) |
|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|

## 0. Before you start

You will work from **Visual Studio Code** on your own computer: you edit the code there and run every command in its integrated terminal.

### 0.1 What you need

- Access to the class Google Cloud project (you need its project ID). Do the clean-up at the end (step 7) so nothing keeps costing money.
- [**Visual Studio Code**](https://code.visualstudio.com/) with the **Python** extension (`ms-python.python`).
- [**Git**](https://git-scm.com/downloads). On Windows it also installs **Git Bash**, the terminal you will use.
- [**Google Cloud CLI**](https://cloud.google.com/sdk/docs/install): it installs `gcloud` and `bq`.


### 0.2 Open the project in VS Code

```bash
git clone https://github.com/AdrianaC304/gcp-CloudRun-lab.git
code gcp-CloudRun-lab
```

Or in VS Code: **File → Open Folder…** and choose the `gcp-CloudRun-lab` folder. You will see all the lab folders (`01_Laboratory`, `02_Impostor`, `03_ExercisesCloudRun`…) in the **Explorer** side bar.

Open the integrated terminal with **Terminal → New Terminal** (`` Ctrl+` ``). It starts in the `gcp-CloudRun-lab` folder, so move into this lab's folder before running any command:

```bash
cd 01_Laboratory
```

🪟 **Windows only:** the terminal must be **Git Bash**, not PowerShell. The project already sets it as the default: if VS Code asks whether you *trust the authors* of the folder, click **Yes**. Check the terminal name at the top right of the terminal panel: it must say **bash**. If it says *powershell*, click **˅** next to **+** → **Git Bash**.
(On Mac it says *zsh*: that's fine, nothing to do.)

### 0.3 Log in to Google Cloud

```bash
gcloud auth login                        # opens the browser: log in with your Google account
gcloud config set project YOUR_PROJECT_ID
gcloud config list                       # check that account and project are correct
```

<p align="right"><a href="#lab-nav">⬆️ Index</a> &nbsp;·&nbsp; <a href="#1-prepare-the-project">1 · Prepare ➡️</a></p>

---

## 1. Prepare the project

Load the lab variables (do it again in every new terminal):

```bash
source setup/00_env.sh
```

Create the **landing bucket**, where the CSV files will arrive, and let the function's service account read it. Its name is `landing-<your name>` (check it with `echo $LANDING_BUCKET`):

```bash
gcloud storage buckets create gs://$LANDING_BUCKET \
  --location=$REGION \
  --uniform-bucket-level-access

gcloud storage buckets add-iam-policy-binding gs://$LANDING_BUCKET \
  --member=serviceAccount:$FN_SA \
  --role=roles/storage.objectViewer
```

Create your **BigQuery dataset**, `lab_<your name>` (check it with `echo $DATASET`), in the same region as the rest of the lab:

```bash
bq mk --dataset --location=$REGION $PROJECT_ID:$DATASET
```

Create the two **tables** in your dataset by running these queries:

```bash
bq query --nouse_legacy_sql "
CREATE TABLE IF NOT EXISTS $DATASET.orders_raw (
  order_id     STRING NOT NULL,
  order_date   DATE   NOT NULL,
  country      STRING,
  product      STRING,
  quantity     INT64,
  unit_price   FLOAT64,
  source_file  STRING,
  ingested_at  TIMESTAMP
)"

bq query --nouse_legacy_sql "
CREATE TABLE IF NOT EXISTS $DATASET.daily_kpis (
  execution    STRING,
  computed_at  TIMESTAMP,
  order_date   DATE,
  country      STRING,
  product      STRING,
  orders       INT64,
  units        INT64,
  revenue      FLOAT64
)"
```

- `orders_raw`: every row of the CSV files, as the function loads it.
- `daily_kpis`: the totals per day, country and product that the job computes.

Check that both tables are there:

```bash
bq ls $DATASET
```

The rest is already prepared in the project: the APIs, the Artifact Registry repository and **one service account per component** with only the permissions it needs (least privilege).

🔎 These are the roles each service account has.

| Service account | Component | Roles |
|---|---|---|
| `fn-on-upload` | function | `eventarc.eventReceiver`, `run.invoker`, `bigquery.jobUser`, `bigquery.dataEditor`, `storage.objectViewer` on your bucket |
| `job-daily-kpis` | job | `bigquery.jobUser`, `bigquery.dataEditor` |
| `run-dashboard` | dashboard | `bigquery.jobUser`, `bigquery.dataViewer`, `run.invoker` on the job |
| `scheduler-kpis` | scheduler | `run.invoker` on the job |

<p align="right"><a href="#0-before-you-start">⬅️ 0 · Start</a> &nbsp;·&nbsp; <a href="#lab-nav">⬆️ Index</a> &nbsp;·&nbsp; <a href="#2-ingest-the-function">2 · Function ➡️</a></p>

---

## 2. Ingest: the function

### 2.1 Deploy and upload the first file

Deploy the `on-upload` function. It runs every time a file is created in the bucket (Cloud Storage trigger through Eventarc):

```bash
gcloud functions deploy $FUNCTION_NAME \
  --gen2 \
  --region=$REGION \
  --runtime=python312 \
  --source=function/on_upload \
  --entry-point=on_upload \
  --trigger-bucket=$LANDING_BUCKET \
  --service-account=$FN_SA \
  --trigger-service-account=$FN_SA \
  --set-env-vars=BQ_TABLE=$DATASET.orders_raw \
  --memory=512Mi \
  --timeout=120s
```

Upload the first file:

```bash
gcloud storage cp data/orders_week1.csv gs://$LANDING_BUCKET/
```

Wait ~30 seconds and check that the data has arrived:

```bash
bq query --nouse_legacy_sql "SELECT COUNT(*) AS total_rows FROM $DATASET.orders_raw"
gcloud functions logs read $FUNCTION_NAME --region=$REGION --limit=10
```

### 2.2 Look at the data quality

Run this query in the **BigQuery console**:

1. Open the [BigQuery console](https://console.cloud.google.com/bigquery) and check that your project is selected at the top.
2. In the **Explorer** panel, expand your project → dataset `lab_<your name>` → table `orders_raw`. Have a look at the **Schema** and **Preview** tabs.
3. Click **＋** (*Untitled query*) to open a new query editor and paste:
   ```sql
   SELECT
     country,
     COUNT(*)                AS total_rows,
     MIN(quantity)           AS min_qty,
     COUNTIF(product = "")   AS empty_product
   FROM lab_<your name>.orders_raw   -- use your dataset (echo $DATASET)
   GROUP BY country
   ORDER BY country
   ```
4. Click **▶ Run** and look at the **Query results** at the bottom.

Notice anything odd? Look at the country codes, the minimum quantities and the empty products.

### 2.3 Upload the second week

```bash
gcloud storage cp data/orders_week2.csv gs://$LANDING_BUCKET/
```

Run the `COUNT(*)` query again. **No new rows arrive.** Find out why in the logs (`gcloud functions logs read $FUNCTION_NAME --region=$REGION` or in **Cloud Logging**).

### 🧩 Challenge 1 · Clean the data

The function trusts its input: dirty rows reach BigQuery, and a single bad number makes it fail for the whole file.

1. Complete the `TODO` in `clean_row()` in `function/on_upload/main.py`.
2. Redeploy (run the same `gcloud functions deploy` command from 2.1), then empty the table and upload both files again:
   ```bash
   bq query --nouse_legacy_sql "TRUNCATE TABLE $DATASET.orders_raw"
   ```
   
      ```bash
   gcloud storage cp data/orders_week1.csv data/orders_week2.csv gs://$LANDING_BUCKET/
   ```

3. Run the data-quality query from 2.2 again: the odd values should be gone.
4. In the logs, the function reports how many rows it dropped from each file. **How many are there?**

   <p align="center"><img src="docs/function_logs.png" alt="Function logs in Cloud Run → on-upload → Observability → Logs" width="650"></p>


<p align="right"><a href="#1-prepare-the-project">⬅️ 1 · Prepare</a> &nbsp;·&nbsp; <a href="#lab-nav">⬆️ Index</a> &nbsp;·&nbsp; <a href="#3-transform-job">3 · Job ➡️</a></p>

## 3. Transform: Job

### 3.1 Deploy and run

Build and deploy the `daily-kpis` job from its source code. It runs as **3 tasks in parallel**:

```bash
gcloud run jobs deploy $JOB_NAME \
  --source=job/daily_kpis \
  --region=$REGION \
  --tasks=3 \
  --parallelism=3 \
  --max-retries=1 \
  --task-timeout=10m \
  --service-account=$JOB_SA \
  --set-env-vars=DATASET=$DATASET
```

Run it:

```bash
gcloud run jobs execute $JOB_NAME --region=$REGION --wait
```

Check the results:

```bash
bq query --nouse_legacy_sql "SELECT * FROM $DATASET.daily_kpis ORDER BY computed_at DESC LIMIT 10"
```

In the console, go to **Cloud Run → Jobs → daily-kpis → Executions** and open the execution: you will see the **3 tasks**.

Do the `orders`, `units` and `revenue` numbers make sense? They are all zero: the query is not finished.

### 🧩 Challenge 2 · Compute the KPIs

1. Complete the `TODO` in `job/daily_kpis/kpis.sql`: replace the three `0` (`orders`, `units`, `revenue`) with the real calculations.

   **Test it first in the BigQuery console.** 

2. Redeploy (run the same `gcloud run jobs deploy` command from 3.1) and run it:
   ```bash
   gcloud run jobs execute $JOB_NAME --region=$REGION --wait
   ```
3. Check the results with the `bq query` from 3.1: the numbers are no longer zero.


### 🧩 Challenge 3 · Observe the parallel tasks

With **3 tasks**, the countries are split among the tasks: each task starts at its own position in the list (`CLOUD_RUN_TASK_INDEX`) and jumps 3 places each time.

<p align="center"><img src="docs/task_split.png" alt="How the countries are split among 3 tasks" width="650"></p>

1. Change the job to 4 tasks and run it again. You don't need to rebuild the image, just update the configuration:
   ```bash
   gcloud run jobs update $JOB_NAME --region=$REGION --tasks=4 --parallelism=4
   gcloud run jobs execute $JOB_NAME --region=$REGION --wait
   ```
2. There are 5 countries: **how are they distributed now?** Look at the `countries [...]` line of each task.

   <p align="center"><img src="docs/task_split_4.png" alt="How the countries are split among 4 tasks" width="650"></p>

3. Put it back to 3 tasks before going on:
   ```bash
   gcloud run jobs update $JOB_NAME --region=$REGION --tasks=3 --parallelism=3
   ```

<p align="right"><a href="#2-ingest-the-function">⬅️ 2 · Function</a> &nbsp;·&nbsp; <a href="#lab-nav">⬆️ Index</a> &nbsp;·&nbsp; <a href="#4-visualize-the-dashboard">4 · Dashboard ➡️</a></p>

---

## 4. Visualize: the dashboard

### 4.1 Deploy the first version (v1)

Build and deploy the `sales-dashboard` service (Streamlit):

```bash
gcloud run deploy $SERVICE_NAME \
  --source=service/sales_dashboard \
  --region=$REGION \
  --service-account=$DASH_SA \
  --set-env-vars=PROJECT_ID=$PROJECT_ID,REGION=$REGION,JOB_NAME=$JOB_NAME,DATASET=$DATASET,APP_VERSION=v1 \
  --no-invoker-iam-check \
  --min-instances=0 \
  --max-instances=2 \
  --memory=1Gi
```

Get its URL:

```bash
gcloud run services describe $SERVICE_NAME --region=$REGION --format='value(status.url)'
```

Open that URL. You will see the headline numbers and **2 charts**.

### 4.2 Allow the dashboard to run the job

Now press the **↻ Refresh** button. It should start a new execution of the `daily-kpis` job... but you get a red error: `403 Permission denied`. 

Each Cloud Run resource runs with its own **service account** (a "robot user" with its own permissions). The dashboard runs as `$DASH_SA`, and that account is **not allowed to run the job by default**.

Give it the `run.invoker` role **on that job only**. It can run `daily-kpis` and nothing else: it cannot modify or delete it, or run other jobs (principle of least privilege):

```bash
gcloud run jobs add-iam-policy-binding $JOB_NAME \
  --region=$REGION \
  --member=serviceAccount:$DASH_SA \
  --role=roles/run.invoker
```

Wait about a minute (permissions take a moment to apply), reload the dashboard and press **↻ Refresh** again. This time it works: check the new execution in **Cloud Run → Jobs → daily-kpis → Executions**.

### 🧩 Challenge 4 · A new chart

Complete the `TODO` in `service/sales_dashboard/app.py`: add the **Top 5 products by revenue** chart.


### 🧩 Challenge 5 · Canary release

Release your version with the new chart **without affecting users**. 

1. Deploy v2 **with 0% of the traffic** and a private test URL (tag `canary`):

   ```bash
   gcloud run deploy $SERVICE_NAME \
     --source=service/sales_dashboard \
     --region=$REGION \
     --service-account=$DASH_SA \
     --set-env-vars=PROJECT_ID=$PROJECT_ID,REGION=$REGION,JOB_NAME=$JOB_NAME,DATASET=$DATASET,APP_VERSION=v2 \
     --no-traffic \
     --tag=canary
   ```
   The tag gives the revision its own URL: the service URL with `canary---` in front. Both reach the **same service**, but Cloud Run reads the prefix and sends you **directly to the tagged revision**, even with 0% of the traffic. Normal users keep seeing v1.

   ```
   https://sales-dashboard-<PROJECT_NUMBER>.europe-west1.run.app           → normal traffic split
   https://canary---sales-dashboard-<PROJECT_NUMBER>.europe-west1.run.app  → always the "canary" revision
   ```

   Get the canary URL (the one starting with `canary---`):
   ```bash
   gcloud run services describe $SERVICE_NAME --region=$REGION --format='value(status.traffic[].url)'
   ```
   Open it and check that the new chart appears (the version shows as `app v2`). The normal URL still shows v1.

2. Send **10%** of the traffic to the new version (90% stays on v1):
   ```bash
   gcloud run services update-traffic $SERVICE_NAME --region=$REGION --to-tags=canary=10
   ```
   Check the split in **Cloud Run → sales-dashboard → Revisions**.

3. Promote v2 to **100%**:
   ```bash
   gcloud run services update-traffic $SERVICE_NAME --region=$REGION --to-latest
   ```


### 🧩 Challenge 6 · Scale to zero

1. **Close every browser tab with the dashboard** (the normal URL and the `canary---` one).

   ⚠️ Streamlit keeps a **websocket** open while the tab is open: a connection that stays alive, like a phone call that nobody hangs up. For Cloud Run that is a request still in progress, so **the instance never shuts down** while the tab is open, even if you don't touch it.

2. Wait 15 minutes without opening the dashboard (you can do step 5 meanwhile).
3. Go to **Cloud Run → sales-dashboard → Observability → Metrics**, set the time range to **Last hour** and scroll down to *Container instance count*. **What happened?** Look also at *Billable container instance time*.

<p align="right"><a href="#3-transform-job">⬅️ 3 · Job</a> &nbsp;·&nbsp; <a href="#lab-nav">⬆️ Index</a> &nbsp;·&nbsp; <a href="#5-scheduler">5 · Scheduler ➡️</a></p>

---

## 5. Scheduler

We want the `daily-kpis` job to run by itself **every night at 02:00 (Madrid time)**, without anyone pressing a button. **Cloud Scheduler** does it: it is a "cron in the cloud" that calls the Cloud Run API to execute the job.

Like the dashboard in 4.2, Cloud Scheduler acts with its own service account (`$SCHED_SA`), so first allow it to run the job:

```bash
gcloud run jobs add-iam-policy-binding $JOB_NAME \
  --region=$REGION \
  --member=serviceAccount:$SCHED_SA \
  --role=roles/run.invoker
```

Create the schedule:

```bash
gcloud scheduler jobs create http $SCHEDULER_NAME \
  --location=$REGION \
  --schedule="0 2 * * *" \
  --time-zone="Europe/Madrid" \
  --uri="https://run.googleapis.com/v2/projects/$PROJECT_ID/locations/$REGION/jobs/${JOB_NAME}:run" \
  --http-method=POST \
  --oauth-service-account-email=$SCHED_SA
```

💡 `"0 2 * * *"` is cron syntax: *minute hour day-of-month month day-of-week* → minute 0, hour 2, every day.

Don't wait until 02:00: force a run now from the console:

<p align="center"><img src="docs/scheduler_force_run.png" alt="Cloud Scheduler: Actions → Force run" width="650"></p>

Then check in **Cloud Run → Jobs → daily-kpis → Executions** that a new execution has started, and reload the dashboard.

<p align="right"><a href="#4-visualize-the-dashboard">⬅️ 4 · Dashboard</a> &nbsp;·&nbsp; <a href="#lab-nav">⬆️ Index</a> &nbsp;·&nbsp; <a href="#6-questions-to-think-about">6 · Questions ➡️</a></p>

---

## 6. Questions to think about

1. Why is the KPI calculation a **job** and not a **service**? And why is ingestion a **function**?
2. Each component has its own service account. What could happen if all three used the same one with the `Editor` role?
3. The dashboard reads `daily_kpis` and not `orders_raw`. What is the advantage, in cost and in speed?
4. The dashboard was deployed as public (`--no-invoker-iam-check`: anyone with the URL can open it). What is the risk in a real company? How would you protect it?
5. If you upload the same CSV twice, what happens to the data? How would you prevent it?

<p align="right"><a href="#5-scheduler">⬅️ 5 · Scheduler</a> &nbsp;·&nbsp; <a href="#lab-nav">⬆️ Index</a> &nbsp;·&nbsp; <a href="#7-clean-up-dont-skip-it">7 · Clean-up ➡️</a></p>

---

## 7. Clean-up (don't skip it!)

Delete what you created:

```bash
gcloud scheduler jobs delete $SCHEDULER_NAME --location=$REGION --quiet
gcloud run services delete $SERVICE_NAME --region=$REGION --quiet
gcloud run jobs delete $JOB_NAME --region=$REGION --quiet
gcloud functions delete $FUNCTION_NAME --gen2 --region=$REGION --quiet
gcloud storage rm --recursive gs://$LANDING_BUCKET
bq rm -r -f --dataset $PROJECT_ID:$DATASET
```

<p align="right"><a href="#6-questions-to-think-about">⬅️ 6 · Questions</a> &nbsp;·&nbsp; <a href="#lab-nav">⬆️ Index</a></p>
