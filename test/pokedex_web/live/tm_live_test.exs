defmodule PokedexWeb.TMLiveTest do
  use PokedexWeb.ConnCase

  import Phoenix.LiveViewTest

  describe "mount" do
    test "renders the page title and key UI elements", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/tms")

      assert html =~ "Machinedex"
      assert contains_selector?(parse(html), "#tm-vg-select")
      assert contains_selector?(parse(html), "#tm-search")
    end

    test "renders category filter pills", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/tms")

      assert html =~ "All categories"
      assert html =~ "Physical"
      assert html =~ "Special"
      assert html =~ "Status"
    end

    test "renders type filter pills", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/tms")

      assert html =~ "All types"
      assert html =~ "Fire"
      assert html =~ "Water"
    end

    test "loads TM data for default version group", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/tms")

      assert html =~ "Showing"
      assert contains_selector?(parse(html), "table")
    end
  end

  describe "filters" do
    test "category filter narrows results", %{conn: conn} do
      {:ok, lv, html_all} = live(conn, ~p"/tms")

      html_phys = lv |> element("button[phx-value-category=physical]") |> render_click()

      all_count = count_showing(html_all)
      phys_count = count_showing(html_phys)

      assert phys_count < all_count
    end

    test "category filter toggles off when clicked again", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/tms")

      lv |> element("button[phx-value-category=physical]") |> render_click()
      html = lv |> element("button[phx-value-category=physical]") |> render_click()

      assert html =~ "All categories"
    end

    test "type filter narrows results", %{conn: conn} do
      {:ok, lv, html_all} = live(conn, ~p"/tms")

      html_fire = lv |> element("button[phx-value-type=fire]") |> render_click()

      all_count = count_showing(html_all)
      fire_count = count_showing(html_fire)

      assert fire_count < all_count
    end

    test "search filters by move name", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/tms")

      render_change(lv, :search, %{"search" => "thunder"})
      html = render(lv)

      showing = count_showing(html)
      assert showing > 0
    end
  end

  describe "sorting" do
    test "clicking column header sorts", %{conn: conn} do
      {:ok, lv, html_default} = live(conn, ~p"/tms")

      html_sorted = lv |> element("th[phx-value-col=move_name]") |> render_click()

      refute html_default == html_sorted
    end

    test "clicking same column toggles direction", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/tms")

      html_asc = lv |> element("th[phx-value-col=move_name]") |> render_click()
      html_desc = lv |> element("th[phx-value-col=move_name]") |> render_click()

      refute html_asc == html_desc
    end
  end

  describe "detail expansion" do
    test "toggling a row shows expanded content", %{conn: conn} do
      {:ok, lv, html} = live(conn, ~p"/tms")

      [key | _] =
        Regex.scan(~r/phx-value-key="([^"]+)"/, html)
        |> Enum.map(fn [_, k] -> k end)

      render_click(lv, :toggle_detail, %{"key" => key})
      html = render(lv)

      assert html =~ "hero-chevron-down-mini"
    end
  end

  describe "version group" do
    test "switching version group reloads data", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/tms")

      render_change(lv, :set_version_group, %{"version_group" => "red-blue"})
      html = render(lv)

      assert html =~ "Red / Blue"
    end

    test "URL param sets version group", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/tms?vg=red-blue")

      assert html =~ "Red / Blue"
    end
  end

  defp parse(html), do: LazyHTML.from_fragment(html)

  defp contains_selector?(parsed, selector) do
    LazyHTML.filter(parsed, selector) != []
  end

  defp count_showing(html) do
    case Regex.run(~r/Showing (\d+) of/, html) do
      [_, count] -> String.to_integer(count)
      _ -> 0
    end
  end
end
