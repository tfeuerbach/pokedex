import "phoenix_html"
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {hooks as colocatedHooks} from "phoenix-colocated/pokedex"
import topbar from "../vendor/topbar"
import "@google/model-viewer"

const PokedexFilter = {
  mounted() {
    this._gen = this.el.dataset.activeGen || "all"
    this._type = this.el.dataset.activeType || "all"
    this._search = (this.el.dataset.activeSearch || "").toLowerCase()
    this._cards = Array.from(this.el.querySelectorAll("[data-pokemon-card]"))
    this._timer = null
    this._applyFilter(false)
    this.handleEvent("pokedex_filter", ({gen, type, search}) => {
      this._gen = gen || "all"
      this._type = type || "all"
      this._search = (search || "").toLowerCase()
      this._applyFilter(true)
    })
  },

  _matches(card) {
    const gMatch = this._gen === "all" || card.dataset.generation === this._gen
    const cardTypes = (card.dataset.types || "").split("|")
    const tMatch = this._type === "all" || this._type.split("|").some(t => cardTypes.includes(t))
    const sMatch = !this._search ||
      card.dataset.name.includes(this._search) ||
      card.dataset.id.startsWith(this._search)
    return gMatch && tMatch && sMatch
  },

  _resetCard(card) {
    card.style.position = ""
    card.style.left = ""
    card.style.top = ""
    card.style.width = ""
    card.style.height = ""
    card.style.zIndex = ""
    card.style.transition = ""
    card.style.transitionDelay = ""
    card.style.transform = ""
    card.style.opacity = ""
    card.style.pointerEvents = ""
  },

  _snap() {
    clearTimeout(this._timer)
    this._cards.forEach(card => {
      this._resetCard(card)
      if (card._show === true) {
        card.style.display = ""
        card.classList.remove("filter-hidden")
      } else if (card._show === false) {
        card.style.display = "none"
        card.classList.add("filter-hidden")
      }
    })
    this.el.style.minHeight = ""
  },

  _applyFilter(animate) {
    this._snap()

    this._cards.forEach(card => { card._show = this._matches(card) })

    if (!animate) {
      this._snap()
      return
    }

    const firstRects = new Map()
    this._cards.forEach(card => {
      if (card.style.display !== "none") {
        firstRects.set(card, card.getBoundingClientRect())
      }
    })

    const departing = []
    const arriving = []
    const staying = []
    this._cards.forEach(card => {
      const wasVis = firstRects.has(card)
      if (!card._show && wasVis) departing.push(card)
      else if (card._show && !wasVis) arriving.push(card)
      else if (card._show && wasVis) staying.push(card)
    })

    if (departing.length === 0 && arriving.length === 0) return

    const gridRect = this.el.getBoundingClientRect()
    this.el.style.minHeight = `${gridRect.height}px`

    departing.forEach(card => {
      const r = firstRects.get(card)
      card.style.transition = "none"
      card.style.position = "absolute"
      card.style.left = `${r.left - gridRect.left}px`
      card.style.top = `${r.top - gridRect.top}px`
      card.style.width = `${r.width}px`
      card.style.height = `${r.height}px`
      card.style.zIndex = "0"
    })

    arriving.forEach(card => {
      card.style.display = ""
      card.style.transition = "none"
      card.classList.add("filter-hidden")
    })

    void this.el.offsetHeight

    staying.forEach(card => {
      const first = firstRects.get(card)
      const last = card.getBoundingClientRect()
      const dx = first.left - last.left
      const dy = first.top - last.top
      if (Math.abs(dx) > 0.5 || Math.abs(dy) > 0.5) {
        card.style.transition = "none"
        card.style.transform = `translate(${dx}px, ${dy}px)`
      }
    })

    void this.el.offsetHeight

    requestAnimationFrame(() => {
      departing.forEach(card => {
        card.style.transition = "opacity 0.25s ease-out, transform 0.25s ease-out"
        card.style.opacity = "0"
        card.style.transform = "scale(0.92)"
        card.style.pointerEvents = "none"
      })

      staying.forEach(card => {
        card.style.transition = "transform 0.35s cubic-bezier(0.25, 0.1, 0.25, 1)"
        card.style.transform = ""
      })

      arriving.forEach((card, i) => {
        const delay = 120 + Math.min(i, 25) * 10
        card.style.transition = `opacity 0.3s ease ${delay}ms, transform 0.3s ease ${delay}ms`
        card.classList.remove("filter-hidden")
      })

      this._timer = setTimeout(() => this._snap(), 700)
    })
  }
}

const PlayCry = {
  mounted() {
    this.el.addEventListener("click", () => {
      const url = this.el.dataset.cryUrl
      if (!url) return
      const audio = new Audio(url)
      audio.volume = 0.5
      audio.play().catch(() => {})
    })
  }
}

const ModelViewer = {
  mounted() {
    const mv = this.el.querySelector("model-viewer")
    if (!mv) return
    const original = mv.getAttribute("src")
    const fallback = original.replace("/shiny/", "/regular/")
    let tried_fallback = false

    mv.addEventListener("error", () => {
      if (!tried_fallback && original !== fallback) {
        tried_fallback = true
        mv.setAttribute("src", fallback)
      } else {
        this.pushEvent("model_load_error", {})
      }
    })
  }
}

const NavSlide = {
  mounted() {
    this._position = () => {
      const nav = this.el
      const pill = nav.querySelector("#nav-pill")
      const links = Array.from(nav.querySelectorAll("a"))
      const idx = parseInt(nav.dataset.tab, 10)
      const link = links[idx]
      if (!link || !pill) return
      const navRect = nav.getBoundingClientRect()
      const linkRect = link.getBoundingClientRect()
      pill.style.left = `${linkRect.left - navRect.left}px`
      pill.style.width = `${linkRect.width}px`
    }

    const nav = this.el
    const pill = nav.querySelector("#nav-pill")
    const current = parseInt(nav.dataset.tab, 10)
    const prev = sessionStorage.getItem("nav-tab")
    sessionStorage.setItem("nav-tab", String(current))

    if (prev !== null && prev !== String(current)) {
      const links = Array.from(nav.querySelectorAll("a"))
      const prevLink = links[parseInt(prev, 10)]
      if (prevLink && pill) {
        const navRect = nav.getBoundingClientRect()
        const prevRect = prevLink.getBoundingClientRect()
        pill.style.transition = "none"
        pill.style.left = `${prevRect.left - navRect.left}px`
        pill.style.width = `${prevRect.width}px`
        void pill.offsetHeight
        pill.style.transition = "left 0.3s cubic-bezier(.4,0,.2,1), width 0.3s cubic-bezier(.4,0,.2,1)"
      }
    }

    this._position()
  },
  updated() {
    this._position()
  }
}

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: {PokedexFilter, PlayCry, ModelViewer, NavSlide, ...colocatedHooks},
})

topbar.config({barColors: {0: "#29d"}, shadowColor: "rgba(0, 0, 0, .3)"})
window.addEventListener("phx:page-loading-start", _info => topbar.show(300))
window.addEventListener("phx:page-loading-stop", _info => topbar.hide())

liveSocket.connect()

// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)
window.liveSocket = liveSocket

if (process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", ({detail: reloader}) => {
    reloader.enableServerLogs()

    let keyDown
    window.addEventListener("keydown", e => keyDown = e.key)
    window.addEventListener("keyup", _e => keyDown = null)
    window.addEventListener("click", e => {
      if(keyDown === "c"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtCaller(e.target)
      } else if(keyDown === "d"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtDef(e.target)
      }
    }, true)

    window.liveReloader = reloader
  })
}
