import { connectStreamSource, disconnectStreamSource } from "@hotwired/turbo"
import { subscribeTo } from "./cable"
import snakeize from "./snakeize"

const confirmedSubscriptions = new WeakSet()

class TurboCableStreamSourceElement extends HTMLElement {
  static observedAttributes = ["channel", "signed-stream-name"]

  constructor() {
    super()
    this.addEventListener("turbo:before-morph-attribute", this.#preserveConnectedAttribute)
  }

  async connectedCallback() {
    connectStreamSource(this)
    const element = this
    this.subscription = await subscribeTo(this.channel, {
      received: this.dispatchMessageEvent.bind(this),
      connected(data) {
        confirmedSubscriptions.add(this)
        element.subscriptionConnected(data)
      },
      disconnected(data) {
        confirmedSubscriptions.delete(this)
        element.subscriptionDisconnected(data)
      }
    })
    if (this.#sharesConfirmedSubscription) {
      confirmedSubscriptions.add(this.subscription)
      if (this.isConnected) this.subscriptionConnected({ reconnected: false })
    }
  }

  disconnectedCallback() {
    disconnectStreamSource(this)
    if (this.subscription) this.subscription.unsubscribe()
    this.subscriptionDisconnected()
  }

  attributeChangedCallback() {
    if (this.subscription) {
      this.disconnectedCallback()
      this.connectedCallback()
    }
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

  // Action Cable confirms a subscription once per identifier, so a subscription
  // created after an identical one was confirmed is never notified
  get #sharesConfirmedSubscription() {
    const { consumer, identifier } = this.subscription
    const peers = (identifier && consumer?.subscriptions?.findAll?.(identifier)) || []
    return peers.some((subscription) => confirmedSubscriptions.has(subscription))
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
