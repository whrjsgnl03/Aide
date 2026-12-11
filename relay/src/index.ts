import { Room } from "./room";
export { Room };

export interface Env {
  ROOM: DurableObjectNamespace;
  FCM_SERVICE_ACCOUNT?: string;
}

const ROOM_PATH = /^\/v1\/room\/([0-9a-f]{32})(\/reset)?$/;

export default {
  async fetch(req: Request, env: Env): Promise<Response> {
    const url = new URL(req.url);
    const m = url.pathname.match(ROOM_PATH);
    if (!m) return new Response("not found", { status: 404 });
    const stub = env.ROOM.get(env.ROOM.idFromName(m[1]));
    return stub.fetch(req);
  },
} satisfies ExportedHandler<Env>;
