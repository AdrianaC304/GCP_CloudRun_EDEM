// index.js
const functions = require('@google-cloud/functions-framework');

// Motivational quotes served by this version of the function.
// In Part 3 of the exercise you add your own quote here and deploy it as v2.
const quotes = [
  "Cada error que depuras hoy es una lección que ya no tendrás que aprender mañana.",
  "No tienes que saberlo todo para empezar; tienes que empezar para llegar a saberlo.",
  "Los grandes sistemas se construyen con pequeños despliegues, uno tras otro."
];

// HTTP function named 'randomQuote' (this is the entry point / --function).
functions.http('randomQuote', (req, res) => {
  const quote = quotes[Math.floor(Math.random() * quotes.length)];

  res.status(200).json({
    quote,
    // APP_VERSION is an environment variable we set on every deploy.
    version: process.env.APP_VERSION || 'unknown',
    // K_REVISION is set automatically by Cloud Run: the revision that answered.
    revision: process.env.K_REVISION || 'local',
    totalQuotes: quotes.length
  });
});
