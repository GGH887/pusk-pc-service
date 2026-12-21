"use strict";

const byId = (rows, id) => rows.find(row => row.id === id);
const money = value => value.toLocaleString("ru-RU") + " ₽";
const dateRu = iso => iso.slice(0, 10).split("-").reverse().join(".");
const stamp = iso => dateRu(iso) + " в " + iso.slice(11, 16);
const total = items => items.reduce((sum, item) => sum + item.quantity * item.unit_price, 0);

function status(order) {
  if (order.cancelled_at) return ["done", "Отменено"];
  if (order.handed_over_at) return ["done", "Выдано"];
  if (order.promised_at) return ["active", "В работе"];
  return ["pending", "Без срока"];
}

// Время на форме и в data.js указано по Владивостоку.
function agree(db, id, date, time, items) {
  const order = byId(db.repair_orders, id);
  if (!order || status(order)[0] !== "pending") {
    return { field: "date", error: "Выберите в списке открытую заявку без срока." };
  }
  if (!date) return { field: "date", error: "Укажите дату выдачи." };
  if (!time) return { field: "time", error: "Укажите время выдачи." };
  const promised_at = date + "T" + time + "+10:00";
  if (!Number.isFinite(Date.parse(promised_at)) || Date.parse(promised_at) <= Date.parse(order.received_at)) {
    return { field: "date", error: "Срок выдачи должен быть позже приёма " + stamp(order.received_at) + "." };
  }
  if (!items.length) return { field: "services", error: "Отметьте хотя бы одну работу." };

  const used = new Set(db.order_services.filter(row => row.repair_order_id === id)
    .map(row => row.service_type_id));
  const additions = [];
  for (const { service_type_id, quantity } of items) {
    const service = byId(db.service_types, service_type_id);
    if (!service || !Number.isFinite(service.base_price) || service.base_price < 0) {
      return { field: "services", error: "Выберите работу с действующей ценой из справочника." };
    }
    if (used.has(service_type_id)) {
      return { field: "services", error: "Работа уже есть в заявке. Укажите количество в одной строке." };
    }
    if (!Number.isInteger(quantity) || quantity < 1 || quantity > 2147483647) {
      return { field: "qty-" + service_type_id, error: "«" + service.name + "» - введите целое количество от 1 до 2 147 483 647." };
    }
    used.add(service_type_id);
    additions.push({ repair_order_id: id, service_type_id, quantity, unit_price: service.base_price });
  }

  // Исходные массивы остаются целыми даже при ошибке в последней строке.
  return { data: {
    ...db,
    repair_orders: db.repair_orders.map(row => row.id === id ? { ...row, promised_at } : row),
    order_services: [...db.order_services, ...additions]
  } };
}

function latest(db, search = "") {
  const query = search.trim().toLowerCase().replace(/^№\s*/, "");
  return [...db.repair_orders]
    .sort((a, b) => Date.parse(b.received_at) - Date.parse(a.received_at) || b.id - a.id)
    .slice(0, 10)
    .map(order => {
      const device = byId(db.devices, order.device_id);
      const client = byId(db.clients, device.client_id).full_name;
      const employee = byId(db.employees, order.employee_id).full_name;
      return { order, device, client, employee };
    })
    .filter(({ order, device, client }) =>
      [order.id, device.inventory_code, device.model, client].some(x => String(x).toLowerCase().includes(query)));
}

let db = initialData;
let selected = 18;
const el = id => document.getElementById(id);
const form = el("agreement");
const search = el("search");

function renderList() {
  const rows = latest(db, search.value);
  el("count").textContent = rows.length;
  el("empty").hidden = rows.length > 0;
  el("reset").hidden = !search.value;
  el("rows").innerHTML = rows.map(({ order, device, client, employee }) => {
    const [style, label] = status(order);
    const icon = device.model.includes("NUC") ? "mini" : device.model.includes("ПК") ? "desktop" : "laptop";
    const deadline = style === "active" ? `<small>до ${dateRu(order.promised_at)}</small>` : "";
    return `<tr>
      <th scope="row"><label><input type="radio" name="order_id" value="${order.id}"
        aria-label="Заявка №${order.id}" ${order.id === selected ? "checked" : ""}>№${order.id}</label></th>
      <td class="device"><div><svg class="icon" aria-hidden="true"><use href="#i-${icon}"/></svg>
        <div>${device.model}<small>${device.inventory_code}</small></div></div></td>
      <td class="people">${client}<small>${employee}</small></td>
      <td class="received"><time datetime="${order.received_at}">${dateRu(order.received_at)}
        <small>${order.received_at.slice(11, 16)}</small></time></td>
      <td class="state"><span class="badge ${style}">${label}</span>${deadline}</td>
    </tr>`;
  }).join("");
  const pending = rows.filter(row => status(row.order)[0] === "pending");
  el("pending").innerHTML = pending.map(({ order }) =>
    `<button class="link" data-order="${order.id}">К заявке №${order.id}</button>`).join("");
  el("hint").textContent = pending.length ? "Для согласования выберите заявку со статусом «Без срока»."
    : "В этом списке нет заявок без срока.";
  el("hint").hidden = !rows.length;
  updateVisibility(rows);
}

function updateVisibility(rows) {
  const current = rows.find(row => row.order.id === selected);
  el("choose").hidden = !!current;
  el("summary").hidden = el("problem").hidden = !current;
  form.hidden = !current || status(current.order)[0] !== "pending";
  el("receipt").hidden = !current || !form.hidden;
}

function readItems() {
  return [...form.querySelectorAll("input[type=checkbox]:checked")].map(box => ({
    service_type_id: Number(box.value),
    quantity: el("qty-" + box.value).valueAsNumber
  }));
}

function updateTotal() {
  for (const box of form.querySelectorAll("input[type=checkbox]")) {
    el("qty-" + box.value).disabled = !box.checked;
  }
  const lines = readItems().map(item => ({
    ...item, unit_price: byId(db.service_types, item.service_type_id)?.base_price
  }));
  el("total").value = lines.every(line => Number.isInteger(line.quantity) && line.quantity > 0
    && line.quantity <= 2147483647) ? money(total(lines)) : "-";
}

function fillForm(order) {
  const nuc = order.id === 18;
  el("date").min = order.received_at.slice(0, 10);
  el("date").value = nuc ? "2026-11-25" : "2026-12-02";
  el("time").value = nuc ? "18:00" : "17:00";
  // Короткий список подходящих работ для каждой из двух неисправностей.
  const ids = nuc ? [1, 19, 20] : [1, 10, 12];
  el("services").innerHTML = ids.map(id => {
    const service = byId(db.service_types, id);
    return `<div class="service">
      <input id="work-${id}" type="checkbox" value="${id}" ${[1, 19].includes(id) ? "checked" : ""}>
      <label for="work-${id}">${service.name}</label>
      <input class="qty" id="qty-${id}" type="number" value="1" min="1" step="1"
        aria-label="Количество - ${service.name}" aria-describedby="services-error">
      <span class="price">${money(service.base_price)}</span>
    </div>`;
  }).join("");
  updateTotal();
}

function showReceipt(order, saved) {
  const lines = db.order_services.filter(row => row.repair_order_id === order.id);
  const next = latest(db).find(row => status(row.order)[0] === "pending");
  el("receipt").innerHTML = `
    <p class="success done">${saved ? "Согласование сохранено · " : ""}${status(order)[1]}</p>
    <p>Срок выдачи <b>${order.promised_at ? stamp(order.promised_at) : "не назначен"}</b></p>
    ${lines.map(line => `<div class="line-item">
      <div>${byId(db.service_types, line.service_type_id).name}
        <small>${line.quantity} × ${money(line.unit_price)}</small></div>
      <span class="price">${money(line.quantity * line.unit_price)}</span></div>`).join("")}
    <div class="total">Итого <b>${money(total(lines))}</b></div>
    ${next ? `<button data-order="${next.order.id}">Согласовать заявку №${next.order.id}</button>` : ""}`;
}

function clearErrors() {
  el("deadline-error").textContent = el("services-error").textContent = "";
  form.querySelectorAll("[aria-invalid]").forEach(node => node.removeAttribute("aria-invalid"));
}

function showDetails(saved = false) {
  const { order, device, client } = latest(db).find(row => row.order.id === selected);
  el("number").textContent = "Заявка №" + selected;
  el("model").textContent = device.model;
  el("code").textContent = device.inventory_code;
  el("client").textContent = client;
  el("problem").textContent = order.problem_description;
  el("picture").hidden = !device.model.includes("NUC");
  clearErrors();
  if (status(order)[0] === "pending") fillForm(order);
  else showReceipt(order, saved);
}

function selectOrder(id) {
  if (selected !== id) {
    selected = id;
    updateVisibility(latest(db, search.value));
    showDetails();
  }
  if (matchMedia("(max-width: 1070px)").matches) el("approval").scrollIntoView();
}

el("rows").addEventListener("click", event => {
  const radio = event.target.closest("tr")?.querySelector("input");
  if (!radio) return;
  radio.checked = true;
  selectOrder(Number(radio.value));
});
el("rows").addEventListener("change", event => selectOrder(Number(event.target.value)));
document.querySelector(".workspace").addEventListener("click", event => {
  const button = event.target.closest("[data-order]");
  if (!button) return;
  search.value = "";
  selectOrder(Number(button.dataset.order));
  renderList();
  el("form-title").focus();
});
search.addEventListener("input", renderList);
el("reset").addEventListener("click", () => {
  search.value = "";
  renderList();
  search.focus();
});
form.addEventListener("input", () => {
  clearErrors();
  updateTotal();
});
form.addEventListener("submit", event => {
  event.preventDefault();
  clearErrors();
  const id = Number(el("rows").querySelector(":checked")?.value);
  const result = agree(db, id, el("date").value, el("time").value, readItems());
  if (result.error) {
    const deadline = ["date", "time"].includes(result.field);
    el(deadline ? "deadline-error" : "services-error").textContent = result.error;
    const input = result.field === "services" ? el("services").querySelector("input") : el(result.field);
    input.setAttribute("aria-invalid", "true");
    input.focus();
    return;
  }
  db = result.data;
  renderList();
  showDetails(true);
  el("form-title").focus();
});

renderList();
showDetails();
