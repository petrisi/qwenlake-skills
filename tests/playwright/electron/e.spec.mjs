import { test, expect, _electron as electron } from "@playwright/test";
test("electron app: fill and save", async () => {
  const app = await electron.launch({ args: ["main.js"] });
  const win = await app.firstWindow();
  await win.getByLabel("Title").fill("Groceries");
  await win.getByRole("button", { name: "Save" }).click();
  await expect(win.getByRole("status")).toHaveText("Saved Groceries");
  console.log("app version:", await app.evaluate(({ app }) => app.getVersion()));
  await app.close();
});
