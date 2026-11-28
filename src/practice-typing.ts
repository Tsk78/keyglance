import { toggleOverlay } from "./overlay";

export default async function Command() {
  await toggleOverlay("practice");
}
