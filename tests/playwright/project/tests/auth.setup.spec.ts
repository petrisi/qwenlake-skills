import { test, expect } from "@playwright/test";

// Sign in once, save the storage state, reuse it (localStorage-based login in this app).
test("saved login state is reused", async ({ browser }) => {
  const state = test.info().outputPath("state.json");
  const ctx1 = await browser.newContext();
  const p1 = await ctx1.newPage();
  await p1.goto("/");
  await p1.getByLabel("Email").fill("grace@example.com");
  await p1.getByLabel("Password").fill("secret");
  await p1.getByRole("button", { name: "Sign in" }).click();
  await expect(p1.getByRole("status")).toHaveText(/Welcome/);
  await ctx1.storageState({ path: state });
  await ctx1.close();

  const ctx2 = await browser.newContext({ storageState: state });
  const p2 = await ctx2.newPage();
  await p2.goto("/");
  await expect(p2.getByRole("status")).toHaveText("Welcome back, grace@example.com");
  await ctx2.close();
});
