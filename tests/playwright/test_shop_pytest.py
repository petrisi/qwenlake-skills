import os
from playwright.sync_api import Page, expect

def test_products_load(page: Page):
    page.goto(os.environ["URL"])
    expect(page.get_by_role("list", name="Product list").get_by_role("listitem")).to_have_count(4)
