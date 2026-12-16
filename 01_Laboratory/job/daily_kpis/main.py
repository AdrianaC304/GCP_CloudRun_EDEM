"""
daily-kpis - Cloud Run job

Reads <DATASET>.orders_raw and writes aggregated KPIs (sales per day,
country and product) into <DATASET>.daily_kpis. DATASET is your own
dataset (lab_<your name>), passed as an environment variable.

The job runs with several tasks in parallel. Each task processes only
its share of the countries, using the environment variables that Cloud
Run sets automatically:

  CLOUD_RUN_TASK_INDEX   which task am I? (0, 1, 2, ...)
  CLOUD_RUN_TASK_COUNT   how many tasks are there in total?
  CLOUD_RUN_EXECUTION    name of this execution (same for all tasks)
"""
import os
import pathlib

from google.cloud import bigquery

TASK_INDEX = int(os.environ.get("CLOUD_RUN_TASK_INDEX", 0))
TASK_COUNT = int(os.environ.get("CLOUD_RUN_TASK_COUNT", 1))
EXECUTION = os.environ.get("CLOUD_RUN_EXECUTION", "local-run")
DATASET = os.environ.get("DATASET")
if not DATASET:
    raise SystemExit("Missing env var DATASET: deploy the job with --set-env-vars=DATASET=$DATASET")

SQL = (pathlib.Path(__file__).parent / "kpis.sql").read_text()

# The countries are split among the tasks, in this order:
# with 3 tasks -> task 0: DE, IT · task 1: ES, PT · task 2: FR
COUNTRIES = ["DE", "ES", "FR", "IT", "PT"]
MY_COUNTRIES = COUNTRIES[TASK_INDEX::TASK_COUNT]  # start at my index, jump TASK_COUNT each time


def main():
    print(f"Task {TASK_INDEX + 1}/{TASK_COUNT} of execution {EXECUTION}: countries {MY_COUNTRIES}")
    if not MY_COUNTRIES:
        print(f"Task {TASK_INDEX + 1}/{TASK_COUNT}: no countries left for me, nothing to do")
        return
    client = bigquery.Client()
    job = client.query(
        SQL,
        job_config=bigquery.QueryJobConfig(
            # Tables without a dataset in kpis.sql (orders_raw, daily_kpis) are read from this one
            default_dataset=f"{client.project}.{DATASET}",
            query_parameters=[
                bigquery.ArrayQueryParameter("countries", "STRING", MY_COUNTRIES),
                bigquery.ScalarQueryParameter("execution", "STRING", EXECUTION),
            ]
        ),
    )
    job.result()
    print(f"Task {TASK_INDEX + 1}/{TASK_COUNT}: {job.num_dml_affected_rows} KPI rows written")


if __name__ == "__main__":
    main()
