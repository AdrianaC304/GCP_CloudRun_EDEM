# Extra Exercises: Cloud Functions & Cloud Run on GCP [![Google Cloud](https://img.shields.io/badge/-Google%20Cloud-4285F4?logo=googlecloud&logoColor=white&labelColor=174EA6)](https://cloud.google.com/run)

This repository contains hands-on exercises for Cloud Functions and Cloud Run on Google Cloud Platform. The goal is to learn how to handle Cloud Storage events, call private services with authentication, and develop production-ready serverless functions.

- Professor: [Adriana Campos](https://github.com/AdrianaC304)



### 🔑 Log in with your Google account

Every `gcloud` command runs with the permissions of your Google account, and your identity tokens come from this login. In **Cloud Shell** you are already logged in: go straight to step 3.

**1. Install the [Google Cloud CLI](https://cloud.google.com/sdk/docs/install)** (only the first time) and check it works:

```
gcloud --version
```

**2. Log in** with the Google account the teacher invited to the project (if no browser opens, add `--no-launch-browser`):

```
gcloud auth login
```

**3. Check the account and choose the project** (use the project ID, not its name). The active account is the one marked with `*`; change it only if it's the wrong one:

```
gcloud auth list
gcloud config set account <YOUR_EMAIL>
gcloud projects list
gcloud config set project <PROJECT_ID>
gcloud config list
```

> 💡 You don't need `gcloud auth application-default login` for these exercises: it is only for running code on your computer that calls Google APIs.

### Variables and APIs

Save some variables to use in all the exercises:

```
export PROJECT_ID=$(gcloud config get-value project | tr -d '\r')
export REGION=europe-west1
export REPOSITORY=cloud-run-exercises
```

```
gcloud services enable cloudbuild.googleapis.com run.googleapis.com artifactregistry.googleapis.com \
  cloudfunctions.googleapis.com eventarc.googleapis.com compute.googleapis.com
```

Do not create a new repository if one already exists.

```
gcloud artifacts repositories create $REPOSITORY \
  --repository-format=docker \
  --location=$REGION
```


## Exercise 1: Versions and Revisions with a Motivational Quotes Function

### 📌 Description

A Cloud Run function returns a random motivational quote. The function itself is simple: the goal of this exercise is to learn **how to work with versions**: deploy a new version without affecting users, test it privately, send it a small part of the traffic (canary), promote it, and roll back in seconds.

Every response tells you which version answered:

```json
{ "quote": "...", "version": "v1", "revision": "random-quote-v1", "totalQuotes": 3 }
```

Key ideas:

| Concept | What it is |
|---|---|
| **Revision** | An immutable snapshot of your function: **code + configuration** (env vars, memory...). Every deploy or config change creates a new one. Old revisions are kept. |
| **Traffic** | Which revisions receive the requests of the main URL, and in which percentage. |
| **Tag** | A name for a revision (`canary`) that gives it its **own private URL**, even with 0% traffic. It must be at least 3 characters long. |

> 💡 Cloud Run functions **are** Cloud Run services. That's why we deploy with `gcloud run deploy --function`, which supports revisions and traffic, and why you see them in the console under **Cloud Run → Services → random-quote → Revisions**.

The function is **private**: you call it with your identity token.

```
cd 03_ExercisesCloudRun/01_CloudFunctions
```

> If you already have a `random-quote` function from a previous session, delete it first: `gcloud run services delete random-quote --region $REGION`

### Part 1: Deploy version v1

```
gcloud run deploy random-quote \
  --source . \
  --function randomQuote \
  --base-image nodejs22 \
  --region $REGION \
  --no-allow-unauthenticated \
  --revision-suffix v1 \
  --set-env-vars APP_VERSION=v1
```

- `--function randomQuote`: the entry point registered in `index.js`.
- `--revision-suffix v1`: names the revision `random-quote-v1` instead of a random name.
- `--set-env-vars APP_VERSION=v1`: the function returns this value in `version`.

Save the URL and a token:

```
URL=$(gcloud run services describe random-quote --region $REGION --format='value(status.url)' | tr -d '\r')
TOKEN=$(gcloud auth print-identity-token | tr -d '\r')
echo $URL
```

First, call it **without** a token. You get `403 Forbidden`: the function is private.

```
curl $URL
```

Now with the token:

```
curl -H "Authorization: Bearer $TOKEN" $URL
```

List the revisions. There is one, with 100% of the traffic:

```
gcloud run revisions list --service random-quote --region $REGION
```

### Part 2: A configuration change is also a new version

Change only an environment variable, without touching the code:

```
gcloud run services update random-quote \
  --region $REGION \
  --revision-suffix v1-1 \
  --update-env-vars APP_VERSION=v1.1
```

```
curl -H "Authorization: Bearer $TOKEN" $URL
gcloud run revisions list --service random-quote --region $REGION
```

Now there are **two revisions**. Both run the same container image; only the configuration is different. `random-quote-v1` still exists, but receives no traffic.

> ❓ Run the same command again with `--revision-suffix v1-1`. What happens, and why?

### Part 3: Deploy v2 without sending it any traffic

Open `index.js` and **add your own motivational quote** to the `quotes` array. Then deploy it as v2 with `--no-traffic` and the tag `canary`:

```
gcloud run deploy random-quote \
  --source . \
  --function randomQuote \
  --base-image nodejs22 \
  --region $REGION \
  --revision-suffix v2 \
  --update-env-vars APP_VERSION=v2 \
  --no-traffic \
  --tag canary
```

> 💡 We don't repeat `--no-allow-unauthenticated`: the service is already private.

The main URL **still answers with v1.1**: your users don't see v2 yet.

```
curl -H "Authorization: Bearer $TOKEN" $URL
```

v2 has its own URL: the main URL with `canary---` in front.

```
V2_URL=$(echo $URL | sed 's#https://#https://canary---#')
curl -H "Authorization: Bearer $TOKEN" $V2_URL
```

You should see `"version": "v2"` and `"totalQuotes": 4`. This is how you test a new version in production **before** anybody uses it.

To see it in the browser, open a proxy to the tag. Use `http://localhost:8080` and stop it with `Ctrl+C`:

```
gcloud run services proxy random-quote --region $REGION --tag canary
```

### Part 4: Canary release, 20% of the traffic to v2

```
gcloud run services update-traffic random-quote --region $REGION --to-tags canary=20
```

Check the split:

```
gcloud run services describe random-quote --region $REGION --format='yaml(status.traffic)'
```

Call the main URL 10 times and count how many answers come from v2:

```
for i in $(seq 1 10); do curl -s -H "Authorization: Bearer $TOKEN" $URL; echo; done
```

> 💡 In a real project, now you would watch the errors and latency of v2 in **Observability** before giving it more traffic.

### Part 5: Promote v2 to 100%

Everything looks good: send all the traffic to the latest revision.

```
gcloud run services update-traffic random-quote --region $REGION --to-latest
```

```
for i in $(seq 1 5); do curl -s -H "Authorization: Bearer $TOKEN" $URL; echo; done
```

### Part 6: Rollback

Imagine your new quote broke something. Go back to v1.1:

```
gcloud run services update-traffic random-quote --region $REGION --to-revisions random-quote-v1-1=100
```

```
curl -H "Authorization: Bearer $TOKEN" $URL
```

### Clean up

```
gcloud run services delete random-quote --region $REGION
```

```
cd ../..
```

## Exercise 2: Playlist Statistics from the Console

### 📌 Description

In this exercise you work **only from the GCP console**, without the terminal.

You create a function that works like a **calculator in the cloud**: you send it a list of songs and it returns a summary of that list. It doesn't save anything and doesn't read from anywhere (no buckets, no BigQuery): it only calculates with the data you send it.

You will learn to:

- Create and deploy a function from the console, with the inline code editor.
- Test it from the console.
- Read its **logs** and see the difference between a correct answer (`200`) and a caller error (`400`).
- Change its **configuration** (an environment variable) and its **code** from the console.

The files are in `03_ExercisesCloudRun/02_CloudFunctions`:

| File | What it is |
|---|---|
| `index.js` | The code of the function |
| `package.json` | Its dependencies |
| `playlist.json` | An example playlist to test it |



### Step 1: Create the function

1. In the search bar at the top of the console, type **Cloud Run** and open it.
2. Click **Write a function** (*Escribir una función*).
3. Fill in the form:
   - **Service name:** `playlist-stats`
   - **Region:** `europe-west1`
   - **Runtime:** `Node.js 22`
   - **Authentication:** **Require authentication** (*Requerir autenticación*)
4. Open **Containers, Volumes, Networking, Security** (*Contenedores, volúmenes, redes y seguridad*), go to the **Variables & Secrets** tab (*Variables y secretos*) and add a variable:
   - Name: `MAX_SONGS`
   - Value: `50`
5. Click **Create** (*Crear*).

### Step 2: Add the code

A code editor opens inside the console, with two example files:

1. In `index.js`, delete everything and paste the content of `index.js` from this folder.
2. In `package.json`, delete everything and paste the content of `package.json` from this folder.
3. In **Function entry point** (*Punto de entrada de la función*), write `playlistStats`. It must match the name in the code: `functions.http('playlistStats', ...)`.
4. Click **Save and redeploy** (*Guardar y volver a implementar*) and wait for the green check (1–2 minutes).

The function expects a playlist like this one (the content of `playlist.json`):

```json
{
  "playlist": "Road trip",
  "songs": [
    { "title": "Highway Lights", "artist": "The Midnight Drive", "genre": "rock", "seconds": 245 },
    { "title": "Summer Code",    "artist": "Luna Beats",         "genre": "pop",  "seconds": 198 },
    ...
  ]
}
```

### Step 3: Test it

1. At the top of the function page, click **Test** (*Prueba*, the ▶ button).
2. A panel opens where you write what you send to the function. Paste the content of `playlist.json`.
3. Run the test. If the panel gives you a `curl` command, run it in **Cloud Shell**, the terminal that opens inside the browser.
4. You get the summary of the playlist:

   ```json
   {
     "playlist": "Road trip",
     "totalSongs": 5,
     "totalDuration": "19:03",
     "averageDuration": "3:49",
     "longestSong": "Serverless Love (5:01)",
     "topArtist": "Luna Beats",
     "genres": { "rock": 2, "pop": 2, "electronic": 1 }
   }
   ```

5. Run the test again, sending only `{}`. Now you get an error `400`: what you sent is not a playlist.

> ❓ Why is a `400` better than a `500` here? Who made the mistake: the function or the caller?

### Step 4: Read the logs

1. Open the **Observability → Logs** tab (*Observabilidad → Registros*).
2. Find the line `Playlist "Road trip" analysed: 5 songs, 19:03`. It is written by the `console.log` in the code.
3. Find the warning `Invalid request body`, from the test with `{}`.

Every `console.log` and `console.warn` in the code ends up here. This is the first place to look when a function doesn't work.

### Step 5: Change the configuration without touching the code

The function rejects playlists with more songs than `MAX_SONGS`.

1. Click **Edit & deploy new revision** (*Editar e implementar nueva revisión*).
2. In **Variables & Secrets**, change `MAX_SONGS` to `3` and click **Deploy** (*Implementar*).
3. Test again with `playlist.json`. Now you get an error: the playlist has 5 songs and the limit is 3.
4. Open the **Revisions** tab (*Historial de revisión*): there are **two revisions**, one for each configuration. It's the same idea as Exercise 1, but from the console.
5. Set `MAX_SONGS` back to `50`.

### Step 6: Change the code (challenge)

1. Open the **Source** tab (*Fuente*) and edit `index.js` so the response also includes:
   - `shortestSong`: the shortest song, in the same format as `longestSong`.
   - `artists`: the number of **different** artists in the playlist.
2. Click **Save and redeploy**, test it, and check that a new revision appears.

### Step 7: Clean up

In the **Cloud Run** list, select `playlist-stats` and click **Delete** (*Borrar*).


## Exercise 3: Generate a Message

### 📌 Description

A Cloud Run service is **private by default**: only identities with permission to invoke it can call it. We keep it private and call it with a token. Flask must listen on `0.0.0.0` and port `8080`.   It runs as a **serverless service** that scales automatically.

> ☁️ **This exercise is done in Cloud Shell**, the terminal that opens inside the browser. Open it with the `>_` icon at the top right of the GCP console. Cloud Shell already has Docker installed and `gcloud` logged in with your account, so you build the image **with Docker inside Cloud Shell** instead of with Cloud Build.

**1. Get the code and set the variables**

```
gcloud config set project <PROJECT_ID>
export PROJECT_ID=$(gcloud config get-value project)
export REGION=europe-west1
export REPOSITORY=cloud-run-exercises
```

**2. Create the Artifact Registry repository** (skip it if it already exists)

```
gcloud artifacts repositories list --location=$REGION
```

```
gcloud artifacts repositories create $REPOSITORY \
  --repository-format=docker \
  --location=$REGION
```

**3. Build the Docker image and push it to Artifact Registry**

```
gcloud auth configure-docker $REGION-docker.pkg.dev --quiet
```

```
docker build -t $REGION-docker.pkg.dev/$PROJECT_ID/$REPOSITORY/hello-flask:latest .
```

```
docker push $REGION-docker.pkg.dev/$PROJECT_ID/$REPOSITORY/hello-flask:latest
```

Confirm the image was created:

```
gcloud artifacts docker images list $REGION-docker.pkg.dev/$PROJECT_ID/$REPOSITORY
```

> 💡 If `docker push` fails with `connection refused`, it's a network hiccup of Cloud Shell: run it again. If it keeps failing, restart Cloud Shell (`⋮` → **Restart**) and repeat the steps.

**4. Deploy the Cloud Run service**

```
gcloud run deploy hello-flask \
  --image $REGION-docker.pkg.dev/$PROJECT_ID/$REPOSITORY/hello-flask:latest \
  --region $REGION \
  --no-allow-unauthenticated
```

**5. Call it with a token**

Now we are going to generate a token to test how to connect to it using authentication:

```
URL=$(gcloud run services describe hello-flask --region $REGION --format='value(status.url)')
TOKEN=$(gcloud auth print-identity-token)
```

```
curl -H "Authorization: Bearer $TOKEN" $URL/
```

```
curl -H "Authorization: Bearer $TOKEN" $URL/health
```

```
curl -X POST $URL/echo \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"hello": "Cloud Run"}'
```

To open it in the browser from Cloud Shell, start the proxy and then click **Web Preview** (the `<>` / eye icon at the top of Cloud Shell) → **Preview on port 8080**. Stop the proxy with `Ctrl+C`.

```
gcloud run services proxy hello-flask --region $REGION
```

```
cd ../..
```


## Exercise 4: Reading and Analyzing Users in BigQuery via Cloud Run

### 📌 Description

In this example, we will read data from a **BigQuery database** to see which users exist and what actions they perform.  

For this exercise, you have a file (`clients.csv`) with random client information. Using the **GCP Console**, go to BigQuery, create a **dataset** (for example `exercises`) and a **new table** (for example `clients`), and upload the `clients.csv` file into it with **schema auto-detect**.

The Cloud Run API provides:

- A list of existing users  
- A list of existing episodes  
- The source of truth for the generator

```
cd 03_ExercisesCloudRun/04_CloudRun
```

In `main.py`, replace `<PROJECT_ID>.<DATASET>.<TABLE_NAME_CLIENTS>` with your table, for example `my-project.exercises.clients`.

Build the Docker Image:

```
gcloud builds submit \
  --tag $REGION-docker.pkg.dev/$PROJECT_ID/$REPOSITORY/users-api:latest .
```

Deploy the Cloud Run Service:

```
gcloud run deploy users-api \
  --image $REGION-docker.pkg.dev/$PROJECT_ID/$REPOSITORY/users-api:latest \
  --platform managed \
  --region $REGION \
  --no-allow-unauthenticated
```

**Who reads BigQuery?**

Your service runs as the **Compute default service account**, not as you. To read the table, that account needs **BigQuery Job User** and **BigQuery Data Viewer**. If `/users` returns an error 500 and the logs say `Access Denied`, that account is missing those roles.

Access All Client Identifiers from the Terminal. Generate an identity token:

```
gcloud auth print-identity-token
```

```
URL=$(gcloud run services describe users-api --region $REGION --format='value(status.url)' | tr -d '\r')
TOKEN=$(gcloud auth print-identity-token | tr -d '\r')
```

Call the Cloud Run API to get the list of users:

```
curl -H "Authorization: Bearer $TOKEN" $URL/users
```

FastAPI also generates interactive documentation. Open it with the proxy: `gcloud run services proxy users-api --region $REGION` and go to `http://localhost:8080/docs`.

***Optional:***

As an extra exercise within Exercise 4, you can implement the following architecture.   In this case, you need to **edit the `main.py` file** so that after reading from BigQuery, it inserts all user identifiers into a **Pub/Sub topic**. Additionally, you need to **modify the function deployment** to set up a **trigger** so that the Cloud Run service executes **every time a new client is inserted**.  

You can create the Pub/Sub topic yourself. Publishing to it from the service needs `roles/pubsub.publisher` for the Compute default service account.

| Database (BigQuery) | >> | API (Cloud Run) | >> | Event Generator | >> | Pub/Sub |



# Real-World Projects

Cloud Functions and Cloud Run are widely used in real-world projects. Beyond the Spotify example we have been working on, below we present two real use cases of these services.

***Use case 1:***

<img src="Image/Usecase1.png" width="1500"/>

***Use case 2:***

<img src="Image/Usecase2.png" width="1500"/>
