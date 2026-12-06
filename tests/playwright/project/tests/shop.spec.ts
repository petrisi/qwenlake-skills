import { test, expect } from "@playwright/test";

test("sign in shows a welcome message", async ({ page }) => {
  await page.goto("/");
  await page.getByLabel("Email").fill("ada@example.com");
  await page.getByLabel("Password").fill("secret");
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page.getByRole("status")).toHaveText("Welcome, ada@example.com");
});

test("wrong password is rejected", async ({ page }) => {
  await page.goto("/");
  await page.getByLabel("Email").fill("ada@example.com");
  await page.getByLabel("Password").fill("nope");
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page.getByRole("status")).toHaveText("Wrong password");
});

test("late products appear and filter (no sleeps)", async ({ page }) => {
  await page.goto("/");
  const list = page.getByRole("list", { name: "Product list" });
  await expect(list.getByRole("listitem")).toHaveCount(4);          // waits for the late API data
  await page.getByLabel("Filter").fill("gl");
  await expect(list.getByRole("listitem")).toHaveText(["Glass jar"]);
});

test("API mocked with page.route", async ({ page }) => {
  await page.route("**/api/items.json", (route) => route.fulfill({ json: ["Mocked teapot"] }));
  await page.goto("/");
  await expect(page.getByRole("list", { name: "Product list" }).getByRole("listitem")).toHaveText(["Mocked teapot"]);
});

test("inert section cannot be used until unlocked (1.65 waits for not-inert)", async ({ page }) => {
  await page.goto("/");
  const del = page.getByRole("button", { name: "Delete all products" });
  await expect(del.click({ timeout: 1500 })).rejects.toThrow(/inert|Timeout/);
  await page.getByRole("button", { name: "Unlock danger zone" }).click();
  await del.click();
  const dialog = page.getByRole("dialog");
  await expect(dialog).toBeVisible();
  await dialog.getByRole("button", { name: "Cancel" }).click();
  await expect(dialog).toBeHidden();
});

test("products section structure (aria snapshot)", async ({ page }) => {
  await page.goto("/");
  await expect(page.getByRole("list", { name: "Product list" }).getByRole("listitem")).toHaveCount(4);
  await expect(page.getByRole("region", { name: "Products" })).toMatchAriaSnapshot(`
    - region "Products":
      - text: Filter
      - textbox "Filter"
      - list "Product list":
        - listitem: Ceramic mug
        - listitem: Steel bottle
        - listitem: Glass jar
        - listitem: Wooden spoon
  `);
});

test("featured card looks right (screenshot baseline)", async ({ page }) => {
  await page.goto("/");
  if (process.env.BREAK_CARD) {
    await page.addStyleTag({ content: ".price { color: #c00 }" });   // a deliberate visual regression
  }
  await expect(page.getByTestId("featured")).toHaveScreenshot("featured-card.png");
});

test("locator.within scopes a search (1.64+)", async ({ page }) => {
  await page.goto("/");
  const save = page.getByRole("button", { name: "Sign in" }).within(page.getByRole("region", { name: "Sign in" }));
  await expect(save).toBeVisible();
});
