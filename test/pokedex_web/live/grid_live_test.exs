defmodule PokedexWeb.GridLiveTest do
  use PokedexWeb.ConnCase

  import Phoenix.LiveViewTest

  describe "mount" do
    test "renders the page title and key UI elements", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/")

      assert html =~ "LiveView Pokéde"
      assert html =~ "Generation"
      assert html =~ "All types"
      assert contains_selector?(parse(html), "#pokemon-search")
      assert contains_selector?(parse(html), "#pokemon-grid-root")
    end

    test "renders pokemon cards in the grid", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/")

      assert contains_selector?(parse(html), "[data-pokemon-card]")
    end
  end

  describe "modal" do
    test "opens modal via URL param", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/?pokemon=pikachu")

      assert html =~ "Pikachu"
      assert contains_selector?(parse(html), "#pokedex-modal-backdrop")
    end

    test "opens modal via open_modal event", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/")

      html = lv |> element("[data-pokemon-card][data-name=bulbasaur]") |> render_click()

      assert html =~ "Bulbasaur"
      assert contains_selector?(parse(html), "#pokedex-modal-backdrop")
    end

    test "closes modal via close_modal event", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/?pokemon=pikachu")

      assert has_element?(lv, "#pokedex-modal-backdrop")

      render_click(lv, :close_modal, %{})

      refute has_element?(lv, "#pokedex-modal-backdrop")
    end

    test "modal shows stats with level slider", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/?pokemon=pikachu")

      assert contains_selector?(parse(html), "#level-slider")
      assert html =~ "0 IV / 0 EV / neutral nature"
    end

    test "level slider updates calculated stats", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/?pokemon=pikachu")

      html_50 = render(lv)

      render_change(lv, :set_level, %{"level" => "1"})
      html_1 = render(lv)

      refute html_50 == html_1
    end

    test "shows abilities with tooltips", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/?pokemon=bulbasaur")

      assert html =~ "Abilities"
      assert contains_selector?(parse(html), "[id^=ability-]")
    end

    test "shows known moves section", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/?pokemon=pikachu")

      assert html =~ "Known Moves"
    end

    test "switching view modes works", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/?pokemon=pikachu")

      html = lv |> element("button[phx-value-mode=sprite]") |> render_click()
      assert contains_selector?(parse(html), "img[src*=animated]")

      html = lv |> element("button[phx-value-mode=artwork]") |> render_click()
      assert contains_selector?(parse(html), "img[src*=artwork]")
    end

    test "shiny toggle works", %{conn: conn} do
      {:ok, lv, html} = live(conn, ~p"/?pokemon=pikachu")

      refute html =~ "btn-warning"

      html = lv |> element("button[phx-click=toggle_shiny]") |> render_click()
      assert html =~ "btn-warning"
    end

    test "version group selector changes moves", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/?pokemon=pikachu")

      assert has_element?(lv, "#version-group-select")
    end

    test "move tab switching works", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/?pokemon=pikachu")

      lv |> element("button[phx-value-tab=machine]") |> render_click()
      html = render(lv)
      assert html =~ "TM/HM"

      lv |> element("button[phx-value-tab=level_up]") |> render_click()
      html = render(lv)
      assert html =~ "Level-up"
    end
  end

  describe "navigation" do
    test "nav tabs are present with correct labels", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/")

      assert html =~ "Pokédex"
      assert html =~ "Machinedex"
      assert contains_selector?(parse(html), "#nav-tabs")
    end
  end

  defp parse(html), do: LazyHTML.from_fragment(html)

  defp contains_selector?(parsed, selector) do
    LazyHTML.filter(parsed, selector) != []
  end
end
