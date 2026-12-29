import { connectStreamSource, disconnectStreamSource } from "@hotwired/turbo"
import { subscribeTo } from "./cable"
import snakeize from "./snakeize"

class TurboCableStreamSourceElement extends HTMLElement {
  static observedAttributes = ["channel", "signed-stream-name"]

  #subscribedChannel = null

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

  subscriptionRejected() {
    this.#subscribedChannel = null
    this.subscription = null
  }

  get channel() {
    const channel = this.getAttribute("channel")
    const signed_stream_name = this.getAttribute("signed-stream-name")
    return { channel, signed_stream_name, ...snakeize({ ...this.dataset }) }
  }

  async #synchronizeSubscription() {
    await Promise.resolve()

    const channel = this.isConnected ? this.channel : null

    if (JSON.stringify(channel) !== JSON.stringify(this.#subscribedChannel)) {
      this.#subscribedChannel = channel

      if (this.subscription) this.subscription.unsubscribe()
      this.subscription = null
      this.subscriptionDisconnected()

      if (channel) this.#subscribe(channel)
    }
  }

  async #subscribe(channel) {
    const subscription = await subscribeTo(channel, {
      received: this.dispatchMessageEvent.bind(this),
      connected: this.subscriptionConnected.bind(this),
      disconnected: this.subscriptionDisconnected.bind(this),
      rejected: this.subscriptionRejected.bind(this)
    })

    if (channel === this.#subscribedChannel) {
      this.subscription = subscription
    } else {
      subscription.unsubscribe()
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
