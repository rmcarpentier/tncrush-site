// Serves the site files and runs the daily tryout reminder job.
export default {
  async fetch(request, env) {
    return env.ASSETS.fetch(request);
  },
  async scheduled(event, env, ctx) {
    ctx.waitUntil(
      fetch("https://rmxanrzcusheoaphljyg.supabase.co/functions/v1/tryout-emails", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ mode: "reminder" }),
      })
    );
  },
};
