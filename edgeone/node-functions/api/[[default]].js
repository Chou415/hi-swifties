import { handle } from "../_lib/handler.js";

export default function onRequest(context) {
  return handle(context.request);
}
