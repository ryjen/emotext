import {Socket} from "phoenix"

export class ChatApp {
  static init() {
    const byId = id => document.getElementById(id)
    const input = byId("chat-input")
    const messages = byId("messages")
    const panel = byId("chat-users")
    const users = panel?.querySelector("ul")
    const token = document.querySelector('meta[name="guardian_token"]')?.content
    if (!input || !messages || !users || !token) return

    const socket = new Socket("/socket", {params: {guardian_token: token}})
    const channel = socket.channel("rooms:lobby")
    const status = byId("connection")
    const send = byId("enter-addon")
    const menu = byId("chat-menu")
    const picker = byId("command-picker")
    const self = users.firstElementChild.textContent.trim()
    let connected = false

    const updateStatus = (online, label) => {
      connected = online
      if (status) {
        status.textContent = label
        status.classList.toggle("online", online)
      }
      send.disabled = !online
    }

    // Render channel values as text, including participant names and action output.
    const avatar = (el, name) => {
      const hue = Array.from(name).reduce((n, ch) => (n * 31 + ch.codePointAt(0)) % 360, 0)
      el.style.setProperty("--hue", name === self ? 258 : hue)
    }
    avatar(users.firstElementChild, self)
    const append = (text, name) => {
      const follow = messages.scrollHeight - messages.scrollTop - messages.clientHeight < 48
      const row = document.createElement("div")
      row.className = name ? "message" : "notice"
      if (name) {
        avatar(row, name)
        const author = document.createElement("strong")
        author.textContent = name === self ? "You" : name
        row.append(author)
      }
      const body = document.createElement("span")
      body.textContent = text
      row.append(body)
      messages.append(row)
      if (messages.childElementCount > 501) messages.children[1].remove()
      if (follow) messages.scrollTop = messages.scrollHeight
    }

    const toggle = byId("action-addon")
    const commands = Array.from(picker.querySelectorAll("[data-input-action]"))
    const showCommands = open => {
      picker.hidden = !open
      toggle.setAttribute("aria-expanded", String(open))
      if (!open) return
      const prefix = input.value.match(/^\/([^\s?]*)$/)?.[1].toLowerCase() || ""
      let count = 0
      for (const button of commands) {
        button.hidden = !button.dataset.inputAction.toLowerCase().startsWith(prefix)
        if (!button.hidden) count++
      }
      byId("match-count").textContent = count ? String(count) : "No matches"
      byId("chat-actions").scrollTop = 0
    }
    const choose = name => {
      const target = input.value.match(/^\/\S+\s+(.+)$/)?.[1] || ""
      input.value = "/" + name + " " + target
      input.setCustomValidity("")
      showCommands(false)
      input.focus()
    }
    toggle.addEventListener("click", () => {
      if (!input.value) input.value = "/"
      showCommands(picker.hidden)
      input.focus()
    })
    byId("close-picker").addEventListener("click", () => {
      showCommands(false)
      input.focus()
    })

    const sendInput = () => {
      const body = input.value.trim()
      if (body === "/" || body === "/?") {
        input.value = "/"
        showCommands(true)
        input.focus()
        return
      }
      if (!body || !connected) return
      if (new TextEncoder().encode(body).length > 4096) {
        input.setCustomValidity("Message too long. Try sending it in parts.")
        input.reportValidity()
        return
      }
      showCommands(false)
      channel.push("msg:input", {body})
      input.value = ""
      input.focus()
    }
    input.addEventListener("input", () => {
      input.setCustomValidity("")
      showCommands(/^\/\S*$/.test(input.value))
    })
    input.addEventListener("keydown", event => {
      if (event.isComposing) return
      if (!picker.hidden && !event.shiftKey && ["Tab", "ArrowDown"].includes(event.key)) {
        const first = commands.find(button => !button.hidden)
        if (first) {
          event.preventDefault()
          if (event.key === "Tab") choose(first.dataset.inputAction)
          else first.focus()
        }
      }
      if (event.key === "Enter") {
        event.preventDefault()
        sendInput()
      }
    })
    send.addEventListener("click", sendInput)
    const showPeople = open => {
      panel.classList.toggle("expanded", open)
      menu.setAttribute("aria-expanded", String(open))
    }
    menu.addEventListener("click", () => showPeople(!panel.classList.contains("expanded")))
    document.addEventListener("keydown", event => {
      if (event.key === "Escape" && !picker.hidden) {
        showCommands(false)
        input.focus()
      }
      if (event.key === "Escape" && panel.classList.contains("expanded")) {
        showPeople(false)
        menu.focus()
      }
    })
    document.body.addEventListener("click", event => {
      const target = event.target
      if (!(target instanceof Element)) return
      if (!menu.contains(target) && !panel.contains(target)) showPeople(false)
      if (!target.closest(".composer")) showCommands(false)
      const choice = target.closest("[data-input-action], [data-input-user]")
      if (!choice) return
      const {inputAction, inputUser} = choice.dataset
      if (inputAction) {
        choose(inputAction)
      } else {
        const prefix = input.value.slice(0, input.selectionStart)
        const insert = (/\S$/.test(prefix) ? " " : "") + inputUser
        input.setRangeText(insert, input.selectionStart, input.selectionEnd, "end")
      }
      showCommands(false)
      showPeople(false)
      input.focus()
    })

    channel.on("msg:self", ({body}) => append(body, self))
    channel.on("msg:new", ({screen_name, body}) => append(body, screen_name))
    channel.on("msg:action", ({action}) => append(action))
    channel.on("msg:sys", ({body}) => append(body))
    const count = () => {
      for (const id of ["count", "people-count"]) {
        if (byId(id)) byId(id).textContent = users.childElementCount
      }
    }
    channel.on("info:user", ({screen_name}) => {
      const name = String(screen_name ?? "")
      if (!name || Array.from(users.children).some(el => el.textContent.trim() === name)) return
      const item = document.createElement("li")
      const button = document.createElement("button")
      item.dataset.inputUser = name
      avatar(item, name)
      button.textContent = name
      item.append(button)
      users.append(item)
      count()
    })
    channel.on("info:room", ({room}) => { byId("chat-room").textContent = room })
    channel.onError?.(() => updateStatus(false, "Reconnecting…"))
    socket.onClose?.(() => updateStatus(false, "Reconnecting…"))
    socket.connect()
    const join = channel.join()
    join.receive("ok", () => {
      updateStatus(true, "Connected")
      // A new ping replays history. Keep only the welcome and current participant.
      while (messages.childElementCount > 1) messages.lastElementChild.remove()
      users.replaceChildren(users.firstElementChild)
      count()
      channel.push("info:ping", {})
    })
    join.receive("error", () => updateStatus(false, "Unable to join"))
    join.receive("timeout", () => updateStatus(false, "Reconnecting…"))
  }
}

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", () => ChatApp.init(), {once: true})
} else {
  ChatApp.init()
}
