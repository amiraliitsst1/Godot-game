// Serves the static Liquid Glass site and streams the complete project zip
// from ordered chunks (each site file is limited to 25 MiB).
const ZIP_PARTS = 4;

async function zipStream(env, origin) {
  let index = 0;
  return new ReadableStream({
    async pull(controller) {
      if (index >= ZIP_PARTS) {
        controller.close();
        return;
      }
      index += 1;
      const path = `/download/parts/part-${String(index).padStart(2, "0")}.bin`;
      const response = await env.ASSETS.fetch(new Request(new URL(path, origin)));
      if (!response.ok || !response.body) {
        if (index === 1) {
          controller.error(new Error("zip part missing"));
          return;
        }
        controller.close();
        return;
      }
      const reader = response.body.getReader();
      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        controller.enqueue(value);
      }
    },
  });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/download/lai-keshi.zip") {
      return new Response(await zipStream(env, url.origin), {
        status: 200,
        headers: {
          "Content-Type": "application/zip",
          "Content-Disposition": 'attachment; filename="Lai-Keshi.zip"',
          "Cache-Control": "no-cache",
        },
      });
    }
    const response = await env.ASSETS.fetch(request);
    if (url.pathname === "/download.json" && response.ok) {
      const headers = new Headers(response.headers);
      headers.set("Cache-Control", "no-cache");
      return new Response(response.body, { status: response.status, headers });
    }
    return response;
  },
};
