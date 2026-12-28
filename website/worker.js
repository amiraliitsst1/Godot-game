// Serves the static Liquid Glass site and forces the project zip to download.
export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const response = await env.ASSETS.fetch(request);
    if (url.pathname === "/download/lai-keshi.zip" && response.ok) {
      const headers = new Headers(response.headers);
      headers.set("Content-Disposition", 'attachment; filename="Lai-Keshi.zip"');
      headers.set("Content-Type", "application/zip");
      headers.set("Cache-Control", "no-cache");
      return new Response(response.body, { status: response.status, headers });
    }
    if (url.pathname === "/download.json" && response.ok) {
      const headers = new Headers(response.headers);
      headers.set("Cache-Control", "no-cache");
      return new Response(response.body, { status: response.status, headers });
    }
    return response;
  },
};
