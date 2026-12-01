# Distributor Order Tracking — API Reference

> Base URL: `https://demo.orderezee.com/ozie-api/`  
> All endpoints require `Authorization: Bearer <token>` header.  
> All responses follow the envelope: `{ success, message, data, errors }`.

---

## Endpoints Overview

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `v1/distributor/pending-orders` | List pending POs waiting for review |
| `POST` | `v1/distributor/pending-orders` | Approve or Reject a PO |
| `GET` | `v1/distributor/dispatch-orders` | List orders ready for dispatch |
| `POST` | `v1/distributor/dispatch-orders` | Dispatch order (with carrier, tracking & WhatsApp) |
| `GET` | `v1/distributor/order-tracking` | Approved + Dispatched orders tracker |
| `GET` | `v1/distributor/order-detail` | Full detail of a single order or PO |

---

## Order Flow (Retailer → Distributor)

```
Retailer places order
        ↓
  [pending-orders]       ← Distributor dekhta hai (po_status = pending)
        ↓ POST approve/reject
  [order-tracking]       ← tab=approved  (invoice_status = Approved)
        ↓  dispatch hota hai
  [order-tracking]       ← tab=dispatched (dispatch_status = Dispatched)
        ↓  retailer receive karta hai
  [order-tracking]       ← dispatch_status = Received ✅
```

### Tracking Stages

| Step | Label | Condition |
|------|-------|-----------|
| 1 | Order Placed | Always |
| 2 | Approved | `invoice_status = 'Approved'` |
| 3 | Dispatched | `dispatch_status IN ('Dispatched')` |
| 4 | Delivered | `dispatch_status = 'Received'` |

---

## 1. `GET v1/distributor/pending-orders`

Distributor ke paas aaye sabhi **pending purchase orders** ki list.

### Query Parameters

| Param | Type | Default | Description |
|-------|------|---------|-------------|
| `page` | int | 1 | Page number |
| `limit` | int | 15 | Items per page (max 100) |
| `search` | string | — | PO number, retailer name, or mobile |
| `start_date` | date | — | Filter from date `YYYY-MM-DD` |
| `end_date` | date | — | Filter to date `YYYY-MM-DD` |

### Response `data`

```json
{
  "summary": { "total_pending": 12 },
  "filters":  { "search": "", "start_date": "", "end_date": "" },
  "pagination": {
    "current_page": 1, "limit": 15,
    "total_items": 12, "total_pages": 1,
    "has_next": false, "has_prev": false
  },
  "orders": [
    {
      "po_id": 5,
      "po_number": "PO-2026-0005",
      "status": "pending",
      "total_amount": 4800.00,
      "item_count": 3,
      "retailer_name": "Sharma Kirana Store",
      "retailer_mobile": "9876543210",
      "retailer_city": "Pune",
      "created_at": "2026-11-10 20:15:00",
      "formatted_date": "10 Nov 2026, 08:15 PM",
      "order_id": 42,
      "retailer_id": 7
    }
  ]
}
```

---

## 2. `POST v1/distributor/pending-orders`

Ek pending PO ko **approve** ya **reject** karo.  
Automatically notification jaati hai — retailer + manufacturer ko.

### Request Body (JSON)

```json
{
  "po_id": 5,
  "action": "approve"
}
```

| Field | Type | Required | Values |
|-------|------|----------|--------|
| `po_id` | int | ✅ | Purchase Order ID |
| `action` | string | ✅ | `"approve"` or `"reject"` |

### Response `data`

```json
{
  "po_id": 5,
  "po_number": "PO-2026-0005",
  "new_status": "approved",
  "action": "approve"
}
```

> [!NOTE]
> Agar PO already approved/rejected hai toh `409 Conflict` milega.

---

## 3. `GET v1/distributor/dispatch-orders`

Approved orders jo dispatch ke liye ready hain unki list.

### Query Parameters

| Param | Type | Default | Description |
|-------|------|---------|-------------|
| `page` | int | 1 | Page number |
| `limit` | int | 15 | Items per page (max 100) |
| `search` | string | — | Invoice number, retailer name, city |

---

## 4. `POST v1/distributor/dispatch-orders`

Order ko physically **dispatched** mark karo with Carrier, Tracking Number, Warehouse & ETA.
- `retailer_orders` table update hoti hai (`dispatch_status = 'Dispatched'`)
- Smartping API se Retailer ko **WhatsApp Message** with Invoice PDF link jaata hai
- Retailer account pe in-app **Notification** trigger hoti hai

### Request Body (JSON)

```json
{
  "order_id": 42,
  "carrier": "BlueDart Express",
  "tracking_no": "BD98234110",
  "warehouse": "Main Hub - Pune",
  "eta": "2026-11-15 14:00"
}
```

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `order_id` | int | ✅ | Order ID |
| `carrier` | string | ✅ | Courier / transport name |
| `tracking_no` | string | ✅ | Tracking / Docket / Waybill number |
| `warehouse` | string | ❌ | Warehouse location name |
| `eta` | string | ❌ | Estimated delivery time |

### Response `data`

```json
{
  "order_id": 42,
  "invoice_number": "INV-2026-0042",
  "dispatch_status": "Dispatched",
  "warehouse": "Main Hub - Pune",
  "carrier": "BlueDart Express",
  "tracking_no": "BD98234110",
  "eta": "2026-11-15 14:00",
  "dispatched_at": "2026-11-10T23:26:00+05:30",
  "whatsapp_sent": true,
  "notification": "Your Order #INV-2026-0042 has been dispatched via BlueDart Express (Tracking: BD98234110)."
}
```

---

## 5. `GET v1/distributor/order-tracking`

Approved aur dispatched orders ki **tracking list** — distributor ke liye.

### Query Parameters

| Param | Type | Default | Description |
|-------|------|---------|-------------|
| `tab` | string | `all` | `approved` / `dispatched` / `all` |
| `page` | int | 1 | Page number |
| `limit` | int | 15 | Max 100 |
| `search` | string | — | Invoice number, retailer name, city |
| `start_date` | date | — | `YYYY-MM-DD` |
| `end_date` | date | — | `YYYY-MM-DD` |

### Response `data`

```json
{
  "tab": "all",
  "counts": {
    "approved": 8,
    "dispatched": 14,
    "all": 22
  },
  "filters":    { "search": "", "start_date": "", "end_date": "" },
  "pagination": { "current_page": 1, "limit": 15, "total_items": 22, "total_pages": 2, "has_next": true, "has_prev": false },
  "orders": [
    {
      "order_id": 42,
      "invoice_number": "INV-2026-0042",
      "retailer_name": "Sharma Kirana Store",
      "salesman_name": "Rahul Verma",
      "city": "Pune",
      "total_amount": 4800.00,
      "invoice_status": "Approved",
      "dispatch_status": "Dispatched",
      "payment_status": "Pending",
      "payment_badge": { "label": "Pending", "color": "warning" },
      "tracking_stage": { "step": 3, "label": "Dispatched" },
      "invoice_pdf_url": "https://demo.orderezee.com/invoices/INV-2026-0042.pdf",
      "payment_method": "Cash on Delivery",
      "order_date": "10 Nov 2026, 08:15 PM",
      "dispatch_date": "11 Nov 2026",
      "created_at": "2026-11-10 20:15:00",
      "dispatched_at": "2026-11-11 10:00:00"
    }
  ]
}
```

### `tracking_stage` Values

| step | label | Matlab |
|------|-------|--------|
| 1 | Pending | PO abhi pending hai |
| 2 | Processing | Approved, dispatch baaki |
| 3 | Dispatched | Maal bheej diya |
| 4 | Delivered | Retailer ne receive kiya |

---

## 4. `GET v1/distributor/order-detail`

Ek order ka **poora detail** — items, invoice, tracking timeline, shipping info sab.

### Query Parameters

| Param | Type | Required | Description |
|-------|------|----------|-------------|
| `order_id` | int | ✅ | Order ID |
| `type` | string | — | `retailer` (default) or `po` |

### `type=retailer` Response `data`

```json
{
  "type": "retailer",
  "order_id": 42,
  "invoice": {
    "invoice_number": "INV-2026-0042",
    "invoice_status": "Approved",
    "payment_status": "Pending",
    "payment_method": "Cash on Delivery",
    "due_date": "25 Nov 2026",
    "invoice_date": "10 Nov 2026",
    "pdf_url": "https://demo.orderezee.com/invoices/INV-2026-0042.pdf"
  },
  "retailer": {
    "name": "Sharma Kirana Store",
    "mobile": "9876543210",
    "city": "Pune",
    "address": "12, MG Road",
    "state": "Maharashtra",
    "pincode": "411001"
  },
  "salesman": {
    "name": "Rahul Verma",
    "mobile": "9123456780"
  },
  "financials": {
    "subtotal": 4500.00,
    "discount": 0.00,
    "gst_amount": 300.00,
    "total_amount": 4800.00
  },
  "shipping": {
    "name": "Sharma Kirana Store",
    "address": "12, MG Road",
    "city": "Pune",
    "state": "Maharashtra",
    "pincode": "411001"
  },
  "tracking": {
    "dispatch_status": "Dispatched",
    "dispatched_at": "11 Nov 2026, 10:00 AM",
    "received_at": null,
    "tracking_number": null,
    "timeline": [
      { "step": 1, "label": "Order Placed", "done": true,  "date": "10 Nov 2026" },
      { "step": 2, "label": "Approved",     "done": true,  "date": "10 Nov 2026" },
      { "step": 3, "label": "Dispatched",   "done": true,  "date": "11 Nov 2026" },
      { "step": 4, "label": "Delivered",    "done": false, "date": null }
    ]
  },
  "items": [
    {
      "item_id": 1,
      "product_id": 10,
      "product_name": "Surf Excel 1kg",
      "quantity": 10,
      "unit_price": 150.00,
      "subtotal": 1500.00,
      "unit": "packet",
      "hsn_code": "3401",
      "gst_percent": 18.0,
      "product_image": "https://demo.orderezee.com/uploads/products/surf.jpg"
    }
  ],
  "item_count": 1,
  "notes": null,
  "order_date": "10 Nov 2026, 08:15 PM",
  "created_at": "2026-11-10 20:15:00"
}
```

### `type=po` Response `data`

```json
{
  "type": "po",
  "po_id": 5,
  "po_number": "PO-2026-0005",
  "po_status": "pending",
  "total_amount": 4800.00,
  "retailer": {
    "id": 7,
    "name": "Sharma Kirana Store",
    "mobile": "9876543210",
    "city": "Pune",
    "address": "12, MG Road"
  },
  "items": [
    {
      "item_id": 1,
      "product_id": 10,
      "product_name": "Surf Excel 1kg",
      "quantity": 10,
      "unit_price": 150.00,
      "subtotal": 1500.00,
      "unit": "packet",
      "hsn_code": "3401",
      "gst_percent": 18.0
    }
  ],
  "item_count": 1,
  "created_at": "2026-11-10 20:15:00",
  "formatted_date": "10 Nov 2026, 08:15 PM",
  "notes": null
}
```

---

## Error Codes

| Code | Meaning |
|------|---------|
| `401` | Token missing / invalid |
| `403` | Access denied (not distributor) |
| `404` | Order / PO not found |
| `409` | PO already approved or rejected |
| `422` | Missing required parameter |
| `500` | Server error |

---

## Files Created

| File | Description |
|------|-------------|
| [`v1/distributor/pending_orders.php`](demo.orderezee.com/ozie-api/v1/distributor/pending_orders.php) | Pending PO list + approve/reject |
| [`v1/distributor/dispatch_orders.php`](demo.orderezee.com/ozie-api/v1/distributor/dispatch_orders.php) | Dispatch pending orders + WhatsApp + Notification |
| [`v1/distributor/order_tracking.php`](demo.orderezee.com/ozie-api/v1/distributor/order_tracking.php) | Approved & dispatched order tracker |
| [`v1/distributor/order_detail.php`](demo.orderezee.com/ozie-api/v1/distributor/order_detail.php) | Single order full detail |
| [`ozie-api/index.php`](demo.orderezee.com/ozie-api/index.php) | Routes registered |

