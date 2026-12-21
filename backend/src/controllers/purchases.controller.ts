import { FastifyRequest, FastifyReply } from 'fastify';
import { getDbPool } from '../db/connection.js';
import { getIstDateString, toDeterministicUuid, toValidUuidOrNull } from '../utils/common.utils.js';

export async function getPurchaseOrdersHandler(req: FastifyRequest, reply: FastifyReply) {
  try {
    const { businessId } = req.query as { businessId?: string };
    const user = (req as any).user;
    const pool = getDbPool();

    let activeBusinessId = (req as any).businessAccess?.businessId || (req.headers['x-business-id'] as string) || businessId;
    if (!activeBusinessId && user?.userId) {
      const bizRes = await pool.query(
        'SELECT id FROM business_profile WHERE owner_id = $1 ORDER BY created_at ASC LIMIT 1',
        [user.userId]
      );
      if (bizRes.rows.length > 0) activeBusinessId = bizRes.rows[0].id;
    }

    if (!activeBusinessId) {
      return reply.send({ success: true, orders: [] });
    }

    const res = await pool.query(
      `SELECT * FROM purchase_orders WHERE business_id = $1 ORDER BY order_no DESC, created_at DESC LIMIT 200`,
      [activeBusinessId]
    );

    return reply.send({
      success: true,
      orders: res.rows.map((row: any) => ({
        id: row.id,
        businessId: row.business_id,
        orderNo: row.order_no,
        date: getIstDateString(row.date),
        dueDate: row.due_date ? getIstDateString(row.due_date) : '',
        partyName: row.party_name || '',
        partyId: row.party_id || '',
        items: typeof row.items_json === 'string' ? JSON.parse(row.items_json) : row.items_json,
        totalAmount: parseFloat(row.total_amount || 0),
        createdAt: row.created_at
      }))
    });
  } catch (error: any) {
    return reply.status(500).send({ success: false, message: error?.message || 'Failed to fetch purchase orders.' });
  }
}

export async function getPurchaseOrderByIdHandler(req: FastifyRequest, reply: FastifyReply) {
  try {
    const { id } = req.params as { id: string };
    const pool = getDbPool();

    const res = await pool.query('SELECT * FROM purchase_orders WHERE id = $1 LIMIT 1', [id]);
    if (res.rows.length === 0) {
      return reply.status(404).send({ success: false, message: 'Purchase order not found.' });
    }

    const row = res.rows[0];
    return reply.send({
      success: true,
      order: {
        id: row.id,
        businessId: row.business_id,
        orderNo: row.order_no,
        date: getIstDateString(row.date),
        dueDate: row.due_date ? getIstDateString(row.due_date) : '',
        partyName: row.party_name || '',
        partyId: row.party_id || '',
        items: typeof row.items_json === 'string' ? JSON.parse(row.items_json) : row.items_json,
        totalAmount: parseFloat(row.total_amount || 0),
        createdAt: row.created_at
      }
    });
  } catch (error: any) {
    return reply.status(500).send({ success: false, message: error?.message || 'Failed to fetch purchase order.' });
  }
}

export async function createPurchaseOrderHandler(req: FastifyRequest, reply: FastifyReply) {
  const pool = getDbPool();
  const client = await pool.connect();

  try {
    const user = (req as any).user;
    const {
      id,
      businessId,
      date,
      dueDate,
      partyName,
      partyId,
      items,
      totalAmount
    } = req.body as any;

    let activeBusinessId = businessId || (req.headers['x-business-id'] as string);
    if (!activeBusinessId && user?.userId) {
      const bizRes = await client.query(
        'SELECT id FROM business_profile WHERE owner_id = $1 ORDER BY created_at ASC LIMIT 1',
        [user.userId]
      );
      if (bizRes.rows.length > 0) activeBusinessId = bizRes.rows[0].id;
    }

    if (!activeBusinessId) {
      client.release();
      return reply.status(400).send({ success: false, message: 'Active business ID required to create purchase order.' });
    }

    // Start ACID Transaction
    await client.query('BEGIN');

    const body = req.body as any || {};
    let nextOrderNo: number;
    if (body.orderNo && parseInt(body.orderNo, 10) > 0) {
      nextOrderNo = parseInt(body.orderNo, 10);
    } else if (body.order_no && parseInt(body.order_no, 10) > 0) {
      nextOrderNo = parseInt(body.order_no, 10);
    } else {
      const maxOrderRes = await client.query(
        `SELECT COALESCE(MAX(order_no), 2000) AS max_ord FROM purchase_orders WHERE business_id = $1`,
        [activeBusinessId]
      );
      nextOrderNo = parseInt(maxOrderRes.rows[0].max_ord, 10) + 1;
    }

    const parsedItems = Array.isArray(items) ? items : (typeof items === 'string' ? JSON.parse(items) : []);
    const parsedTotal = parseFloat(totalAmount || 0);
    const orderDate = getIstDateString(date);
    const orderDueDate = dueDate ? getIstDateString(dueDate) : null;

    const validId = id ? toDeterministicUuid(id) : null;
    const validPartyId = toValidUuidOrNull(partyId);

    // 2. Insert into purchase_orders
    const insertRes = await client.query(
      `INSERT INTO purchase_orders (
        id, business_id, order_no, date, due_date, party_name, party_id, items_json, total_amount
      ) VALUES (
        COALESCE($1, gen_random_uuid()), $2, $3, $4, $5, $6, $7, $8, $9
      ) RETURNING *`,
      [
        validId,
        activeBusinessId,
        nextOrderNo,
        orderDate,
        orderDueDate,
        partyName || 'Vendor',
        validPartyId,
        JSON.stringify(parsedItems),
        parsedTotal
      ]
    );

    const createdOrder = insertRes.rows[0];

    // 3. Atomically increment inventory stock for each line item
    for (const item of parsedItems) {
      const qty = parseInt(item.qty || 1, 10);
      const itemId = item.id;
      const itemName = item.itemName || item.name;
      const validItemId = toValidUuidOrNull(itemId);

      if (validItemId) {
        await client.query(
          `UPDATE items SET stock = stock + $1 WHERE id = $2 AND business_id = $3`,
          [qty, validItemId, activeBusinessId]
        );
      } else if (itemName) {
        await client.query(
          `UPDATE items SET stock = stock + $1 WHERE LOWER(name) = LOWER($2) AND business_id = $3`,
          [qty, itemName, activeBusinessId]
        );
      }
    }

    // 4. Ledger integrity: party opening_balance represents initial balance and is preserved without mutation.

    // 5. Activity log
    let logMemberId = null;
    let logMemberName = null;
    try {
      const cleanPhone = (user.phone || '').replace(/\D/g, '').slice(-10);
      const mRes = await client.query(
        `SELECT id, name FROM team_members 
         WHERE business_id = $1 AND (user_id = $2 OR (phone IS NOT NULL AND RIGHT(phone, 10) = $3))
         LIMIT 1`,
        [activeBusinessId, user.userId, cleanPhone]
      );
      if (mRes.rows.length > 0) {
        logMemberId = mRes.rows[0].id;
        logMemberName = mRes.rows[0].name;
      }
    } catch (_) {}

    const targetParty = partyName || 'Vendor';
    await client.query(
      `INSERT INTO activity_logs (business_id, user_id, user_name, module, action, details, member_id, member_name, activity_type, title, subtitle, amount)
       VALUES ($1, $2, $3, 'Purchases', 'CREATE', $4, $5, $6, 'itemPurchased', 'Item Purchased', $7, $8)`,
      [
        activeBusinessId,
        user.userId,
        user.phone || 'User',
        `Purchase Order #${nextOrderNo} created for total ₹${parsedTotal.toFixed(2)}`,
        logMemberId,
        logMemberName,
        `PO #${nextOrderNo} - ${targetParty}`,
        parsedTotal
      ]
    );

    await client.query('COMMIT');
    client.release();

    return reply.status(201).send({
      success: true,
      message: 'Purchase order created successfully',
      order: {
        id: createdOrder.id,
        businessId: createdOrder.business_id,
        orderNo: createdOrder.order_no,
        date: getIstDateString(createdOrder.date),
        totalAmount: parseFloat(createdOrder.total_amount),
        partyName: createdOrder.party_name,
        partyId: createdOrder.party_id,
        items: parsedItems,
        createdAt: createdOrder.created_at
      }
    });
  } catch (error: any) {
    await client.query('ROLLBACK');
    client.release();
    console.error('Create Purchase Order Error:', error);
    return reply.status(500).send({ success: false, message: error?.message || 'Failed to create purchase order.' });
  }
}

export async function updatePurchaseOrderHandler(req: FastifyRequest, reply: FastifyReply) {
  const pool = getDbPool();
  const client = await pool.connect();

  try {
    const access = (req as any).businessAccess;
    const activeBusinessId = access?.businessId || (req.headers['x-business-id'] as string);
    const { id } = req.params as { id: string };
    const targetId = toDeterministicUuid(id);

    if (!activeBusinessId) {
      client.release();
      return reply.status(400).send({ success: false, message: 'Business ID is required.' });
    }

    const { orderNo, date, dueDate, partyName, partyId, items, totalAmount } = req.body as any;

    await client.query('BEGIN');

    const existingRes = await client.query(
      `SELECT * FROM purchase_orders WHERE id = $1 AND business_id = $2 LIMIT 1`,
      [targetId, activeBusinessId]
    );

    if (existingRes.rows.length === 0) {
      await client.query('ROLLBACK');
      client.release();
      return reply.status(404).send({ success: false, message: 'Purchase order not found.' });
    }

    // 1. Reverse stock addition for previous items
    const rawOldItems = existingRes.rows[0].items_json;
    const oldItems: any[] = typeof rawOldItems === 'string' ? JSON.parse(rawOldItems) : (rawOldItems || []);
    for (const item of oldItems) {
      const qty = parseInt(item.qty || item.quantity || 0, 10);
      if (qty <= 0) continue;
      const validItemId = toValidUuidOrNull(item.id || item.itemId);
      const itemName = item.itemName || item.name;
      if (validItemId) {
        await client.query(
          `UPDATE items SET stock = GREATEST(0, stock - $1), updated_at = CURRENT_TIMESTAMP WHERE id = $2 AND business_id = $3`,
          [qty, validItemId, activeBusinessId]
        );
      } else if (itemName) {
        await client.query(
          `UPDATE items SET stock = GREATEST(0, stock - $1), updated_at = CURRENT_TIMESTAMP WHERE LOWER(TRIM(name)) = LOWER(TRIM($2)) AND business_id = $3`,
          [qty, String(itemName), activeBusinessId]
        );
      }
    }

    const parsedItems = Array.isArray(items) ? items : (typeof items === 'string' ? JSON.parse(items) : oldItems);
    const parsedTotal = totalAmount !== undefined ? parseFloat(totalAmount || 0) : parseFloat(existingRes.rows[0].total_amount || 0);
    const orderDate = date ? getIstDateString(date) : getIstDateString(existingRes.rows[0].date);
    const orderDueDate = dueDate !== undefined
      ? (dueDate ? getIstDateString(dueDate) : null)
      : (existingRes.rows[0].due_date ? getIstDateString(existingRes.rows[0].due_date) : null);
    const validPartyId = partyId !== undefined ? toValidUuidOrNull(partyId) : existingRes.rows[0].party_id;

    const updateRes = await client.query(
      `UPDATE purchase_orders SET
        order_no = COALESCE($1, order_no),
        date = $2,
        due_date = $3,
        party_name = COALESCE($4, party_name),
        party_id = $5,
        items_json = $6,
        total_amount = $7,
        updated_at = CURRENT_TIMESTAMP
      WHERE id = $8 AND business_id = $9
      RETURNING *`,
      [
        orderNo !== undefined ? parseInt(orderNo, 10) : null,
        orderDate,
        orderDueDate,
        partyName ?? null,
        validPartyId,
        JSON.stringify(parsedItems),
        parsedTotal,
        targetId,
        activeBusinessId,
      ]
    );

    // 2. Increment stock for updated items
    for (const item of parsedItems) {
      const qty = parseInt(item.qty || item.quantity || 0, 10);
      if (qty <= 0) continue;
      const validItemId = toValidUuidOrNull(item.id || item.itemId);
      const itemName = item.itemName || item.name;
      if (validItemId) {
        await client.query(
          `UPDATE items SET stock = stock + $1, updated_at = CURRENT_TIMESTAMP WHERE id = $2 AND business_id = $3`,
          [qty, validItemId, activeBusinessId]
        );
      } else if (itemName) {
        await client.query(
          `UPDATE items SET stock = stock + $1, updated_at = CURRENT_TIMESTAMP WHERE LOWER(TRIM(name)) = LOWER(TRIM($2)) AND business_id = $3`,
          [qty, String(itemName), activeBusinessId]
        );
      }
    }

    await client.query('COMMIT');
    client.release();

    const updatedOrder = updateRes.rows[0];
    return reply.send({
      success: true,
      message: 'Purchase order updated successfully',
      order: {
        id: updatedOrder.id,
        orderNo: updatedOrder.order_no,
        date: getIstDateString(updatedOrder.date),
        dueDate: updatedOrder.due_date ? getIstDateString(updatedOrder.due_date) : null,
        totalAmount: parseFloat(updatedOrder.total_amount),
        partyName: updatedOrder.party_name,
        partyId: updatedOrder.party_id,
        items: parsedItems,
      },
    });
  } catch (error: any) {
    await client.query('ROLLBACK');
    client.release();
    console.error('Update Purchase Order Error:', error);
    return reply.status(500).send({ success: false, message: error?.message || 'Failed to update purchase order.' });
  }
}

export async function deletePurchaseOrderHandler(req: FastifyRequest, reply: FastifyReply) {
  const pool = getDbPool();
  const client = await pool.connect();

  try {
    const access = (req as any).businessAccess;
    const activeBusinessId = access?.businessId || (req.headers['x-business-id'] as string);
    const { id } = req.params as { id: string };
    const targetId = toDeterministicUuid(id);

    if (!activeBusinessId) {
      client.release();
      return reply.status(400).send({ success: false, message: 'Business ID is required.' });
    }

    await client.query('BEGIN');
    const existingRes = await client.query(
      `SELECT items_json FROM purchase_orders WHERE id = $1 AND business_id = $2 LIMIT 1`,
      [targetId, activeBusinessId]
    );

    if (existingRes.rows.length > 0) {
      const rawItems = existingRes.rows[0].items_json;
      const items: any[] = typeof rawItems === 'string' ? JSON.parse(rawItems) : (rawItems || []);
      for (const item of items) {
        const qty = parseInt(item.qty || item.quantity || 0, 10);
        if (qty <= 0) continue;
        if (item.itemId) {
          await client.query(
            `UPDATE items SET stock = GREATEST(0, stock - $1), updated_at = CURRENT_TIMESTAMP WHERE id = $2 AND business_id = $3`,
            [qty, toDeterministicUuid(item.itemId), activeBusinessId]
          );
        } else if (item.name || item.itemName) {
          await client.query(
            `UPDATE items SET stock = GREATEST(0, stock - $1), updated_at = CURRENT_TIMESTAMP WHERE LOWER(TRIM(name)) = LOWER(TRIM($2)) AND business_id = $3`,
            [qty, String(item.name || item.itemName), activeBusinessId]
          );
        }
      }
      await client.query(
        `DELETE FROM purchase_orders WHERE id = $1 AND business_id = $2`,
        [targetId, activeBusinessId]
      );
      await client.query(
        `DELETE FROM payments WHERE id = $1 AND business_id = $2`,
        [toDeterministicUuid(`${id}_pay`), activeBusinessId]
      );
    }

    await client.query('COMMIT');
    client.release();
    return reply.send({ success: true, message: 'Purchase order deleted successfully' });
  } catch (error: any) {
    await client.query('ROLLBACK');
    client.release();
    console.error('Delete Purchase Order Error:', error);
    return reply.status(500).send({ success: false, message: error?.message || 'Failed to delete purchase order.' });
  }
}
