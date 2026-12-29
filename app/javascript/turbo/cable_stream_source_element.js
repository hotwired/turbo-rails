import { connectStreamSource, disconnectStreamSource } from "@hotwired/turbo"
import { subscribeTo } from "./cable"
import snakeize from "./snakeize"

class TurboCableStreamSourceElement extends HTMLElement {
  static observedAttributes = ["channel", "signed-stream-name"]

  #identifier = JSON.stringify(null)
  #subscriptionGeneration = 0

  constructor() {
    super()
    this.addEventListener("turbo:before-morph-attribute", this.#preserveConnectedAttribute)
  }

  connectedCallback() {
    connectStreamSource(this)
    this.#synchronizeSubscription()
  }

  disconnectedCallback() {
    disconnectStreamSource(this)
    this.#synchronizeSubscription()
  }

  attributeChangedCallback() {
    this.#synchronizeSubscription()
  }

  dispatchMessageEvent(data) {
    const event = new MessageEvent("message", { data })
    return this.dispatchEvent(event)
  }

  subscriptionConnected() {
    this.setAttribute("connected", "")
  }

  subscriptionDisconnected() {
    this.removeAttribute("connected")
  }

  get channel() {
    const channel = this.getAttribute("channel")
    const signed_stream_name = this.getAttribute("signed-stream-name")
    return { channel, signed_stream_name, ...snakeize({ ...this.dataset }) }
  }

  async #synchronizeSubscription() {
    await Promise.resolve()

    const channel = this.isConnected ? this.channel : null
    const identifier = JSON.stringify(channel)
    if (identifier === this.#identifier) return

    this.#identifier = identifier
    const generation = ++this.#subscriptionGeneration

    if (this.subscription) this.subscription.unsubscribe()
    this.subscription = null
    this.subscriptionDisconnected()

    if (channel) {
      const subscription = await subscribeTo(channel, {
        received: (data) => { if (generation === this.#subscriptionGeneration) this.dispatchMessageEvent(data) },
        connected: () => { if (generation === this.#subscriptionGeneration) this.subscriptionConnected() },
        disconnected: () => { if (generation === this.#subscriptionGeneration) this.subscriptionDisconnected() }
      })

      if (generation === this.#subscriptionGeneration) {
        this.subscription = subscription
      } else {
        subscription.unsubscribe()
      }
    }
  }

  #preserveConnectedAttribute = (event) => {
    if (event.target === this && event.detail.attributeName === "connected") {
      event.preventDefault()
    }
  }
}


if (customElements.get("turbo-cable-stream-source") === undefined) {
  customElements.define("turbo-cable-stream-source", TurboCableStreamSourceElement)
}
