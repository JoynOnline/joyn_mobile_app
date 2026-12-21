import { FastifyRequest, FastifyReply } from 'fastify';
import { send2FactorOtp, verify2FactorOtp } from '../services/sms.service.js';
import { deleteCache } from '../redis/client.js';
import { getDbPool } from '../db/connection.js';
import { ensureTeamPresenceSchema } from './team.controller.js';

async function recordTeamMemberLogin(pool: any, userId: string, cleanPhone: string, cleanEmail: string) {
  try {
    await ensureTeamPresenceSchema(pool);
    const conditions: string[] = ['user_id = $1'];
    const params: any[] = [userId];
    if (cleanPhone && cleanPhone.length >= 10) {
      params.push(cleanPhone, `+91${cleanPhone}`);
      conditions.push(`phone = $${params.length - 1} OR phone = $${params.length} OR RIGHT(phone, 10) = $${params.length - 1}`);
    }
    if (cleanEmail) {
      params.push(cleanEmail);
      conditions.push(`LOWER(email) = $${params.length}`);
    }

    const updated = await pool.query(
      `UPDATE team_members
       SET is_online = 1, last_login_at = CURRENT_TIMESTAMP
       WHERE (${conditions.join(' OR ')}) AND COALESCE(invite_status, 'accepted') = 'accepted' AND is_active = 1
       RETURNING id, business_id`,
      params
    );
    for (const row of updated.rows) {
      await pool.query(
        `INSERT INTO team_member_sessions (business_id, team_member_id, user_id, event_type, device_info)
         VALUES ($1, $2, $3, 'LOGIN', 'Mobile App Login')`,
        [row.business_id, row.id, userId]
      );
    }
  } catch (err) {
    console.error('recordTeamMemberLogin error:', err);
  }
}

export async function sendOtpHandler(req: FastifyRequest, reply: FastifyReply) {
  try {
    const { phoneNumber } = req.body as { phoneNumber?: string };
    if (!phoneNumber) {
      return reply.status(400).send({ success: false, message: 'Phone number is required.' });
    }

    const result = await send2FactorOtp(phoneNumber);
    return reply.send(result);
  } catch (error: any) {
    return reply.status(400).send({ success: false, message: error?.message || 'Failed to send OTP.' });
  }
}

export async function verifyOtpHandler(req: FastifyRequest, reply: FastifyReply) {
  try {
    const { phoneNumber, otp } = req.body as { phoneNumber?: string; otp?: string };
    if (!phoneNumber || !otp) {
      return reply.status(400).send({ success: false, message: 'Phone number and OTP are required.' });
    }

    const isValid = await verify2FactorOtp(phoneNumber, otp);
    if (!isValid) {
      return reply.status(401).send({ success: false, message: 'Invalid or expired OTP.' });
    }

    const cleanPhone = phoneNumber.replace(/\D/g, '').slice(-10);
    const pool = getDbPool();

    // 1. Fetch or Insert User in PostgreSQL
    let userResult = await pool.query('SELECT * FROM users WHERE phone_number = $1', [cleanPhone]);
    let user;

    if (userResult.rows.length === 0) {
      const newUserRes = await pool.query(
        `INSERT INTO users (phone_number, full_name) VALUES ($1, $2) RETURNING *`,
        [cleanPhone, 'User ' + cleanPhone.slice(-4)]
      );
      user = newUserRes.rows[0];
    } else {
      user = userResult.rows[0];
    }

    // 2. Delete used OTP
    await deleteCache(`otp:${cleanPhone}`);

    // 3. Auto-link team_members with this user_id if invited previously & record online login
    await ensureTeamPresenceSchema(pool);
    await pool.query(
      `UPDATE team_members
       SET user_id = $1
       WHERE (phone = $2 OR phone = $3 OR RIGHT(phone, 10) = $2) AND user_id IS NULL`,
      [user.id, cleanPhone, `+91${cleanPhone}`]
    );
    await recordTeamMemberLogin(pool, user.id, cleanPhone, '');

    // 4. Issue Asymmetric RSA / JWT Token
    const tokenPayload = { userId: user.id, phone: user.phone_number };
    const accessToken = (req.server as any).jwt.sign(tokenPayload, { expiresIn: '15d' });

    // 5. Fetch Owned Businesses
    let ownedRes = await pool.query(
      `SELECT b.*, 'Owner' as user_role, true as is_owner
       FROM business_profile b 
       WHERE b.owner_id = $1 
       ORDER BY b.created_at DESC`,
      [user.id]
    );

    // Ensure Google Play Review test account always has a pre-created business
    if (cleanPhone === '8287438369' && ownedRes.rows.length === 0) {
      const insertedBiz = await pool.query(
        `INSERT INTO business_profile (
          owner_id, business_name, owner_name, gst_number, business_type,
          business_category, phone1, email, address, state
        ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
        RETURNING *`,
        [
          user.id,
          'Google Play Review',
          'Play Review Team',
          '',
          'Retail Business',
          'General Merchant',
          '8287438369',
          'review@joynonline.in',
          'New Delhi, India',
          'Delhi'
        ]
      );
      if (insertedBiz.rows.length > 0) {
        const createdBiz = insertedBiz.rows[0];
        await pool.query(
          `INSERT INTO roles (business_id, name, access_sales, access_purchase, access_inventory, access_reports, access_admin, access_party_details)
           VALUES ($1, $2, 1, 1, 1, 1, 1, 1)`,
          [createdBiz.id, 'Admin']
        );
        ownedRes = await pool.query(
          `SELECT b.*, 'Owner' as user_role, true as is_owner
           FROM business_profile b 
           WHERE b.owner_id = $1 
           ORDER BY b.created_at DESC`,
          [user.id]
        );
      }
    }

    // 6. Fetch Active & Pending Member Businesses (exclude rejected)
    const memberRes = await pool.query(
      `SELECT b.*, tm.id as team_member_id, COALESCE(tm.invite_status, 'accepted') as invite_status,
              tm.name as member_name, COALESCE(r.name, 'Staff') as user_role, false as is_owner,
              COALESCE(r.access_sales, 1) as access_sales,
              COALESCE(r.access_purchase, 1) as access_purchase,
              COALESCE(r.access_inventory, 1) as access_inventory,
              COALESCE(r.access_reports, 0) as access_reports,
              COALESCE(r.access_admin, 0) as access_admin,
              COALESCE(r.access_party_details, 1) as access_party_details
       FROM team_members tm
       JOIN business_profile b ON tm.business_id = b.id
       LEFT JOIN roles r ON tm.role_id = r.id
       WHERE (tm.user_id = $1 OR tm.phone = $2 OR tm.phone = $3 OR RIGHT(tm.phone, 10) = $2)
         AND tm.is_active = 1
         AND COALESCE(tm.invite_status, 'pending') <> 'rejected'
       ORDER BY tm.created_at DESC`,
      [user.id, cleanPhone, `+91${cleanPhone}`]
    );

    const ownedIds = new Set(ownedRes.rows.map((r: any) => r.id));
    const allRows = [
      ...ownedRes.rows,
      ...memberRes.rows.filter((r: any) => !ownedIds.has(r.id))
    ];

    return reply.send({
      success: true,
      message: 'Authentication successful',
      accessToken,
      user: {
        id: user.id,
        phoneNumber: user.phone_number,
        fullName: user.full_name,
        email: user.email,
        createdAt: user.created_at
      },
      hasCreatedBusiness: allRows.length > 0,
      businesses: allRows.map((b: any) => ({
        id: b.id,
        businessName: b.business_name,
        ownerName: b.owner_name,
        gstNumber: b.gst_number,
        businessType: b.business_type,
        businessCategory: b.business_category,
        phone1: b.phone1,
        email: b.email,
        address: b.address,
        state: b.state,
        userRole: b.user_role || (b.is_owner ? 'Owner' : 'Staff'),
        isOwner: b.is_owner === true,
        teamMemberId: b.is_owner ? null : (b.team_member_id || null),
        inviteStatus: b.is_owner ? 'accepted' : (b.invite_status || 'pending'),
        permissions: b.is_owner ? {
          accessSales: true,
          accessPurchase: true,
          accessInventory: true,
          accessReports: true,
          accessAdmin: true,
          accessPartyDetails: true
        } : {
          accessSales: b.access_sales === 1 || b.access_sales === true,
          accessPurchase: b.access_purchase === 1 || b.access_purchase === true,
          accessInventory: b.access_inventory === 1 || b.access_inventory === true,
          accessReports: b.access_reports === 1 || b.access_reports === true,
          accessAdmin: b.access_admin === 1 || b.access_admin === true,
          accessPartyDetails: b.access_party_details === 1 || b.access_party_details === true
        }
      }))
    });
  } catch (error: any) {
    console.error('Verify OTP Error:', error);
    return reply.status(500).send({ success: false, message: error?.message || 'Verification failed.' });
  }
}

export async function googleAuthHandler(req: FastifyRequest, reply: FastifyReply) {
  try {
    const { email, displayName, photoUrl, idToken } = req.body as {
      email?: string;
      displayName?: string;
      photoUrl?: string;
      idToken?: string;
    };

    if (!email) {
      return reply.status(400).send({ success: false, message: 'Google account email is required.' });
    }

    const pool = getDbPool();
    const cleanEmail = email.trim().toLowerCase();

    // 1. Fetch or Insert User in PostgreSQL
    let userResult = await pool.query('SELECT * FROM users WHERE email = $1', [cleanEmail]);
    let user;

    if (userResult.rows.length === 0) {
      try {
        await pool.query("UPDATE users SET phone_number = NULL WHERE phone_number = ''");
      } catch (_) {}

      const newUserRes = await pool.query(
        `INSERT INTO users (email, full_name, phone_number) VALUES ($1, $2, $3) RETURNING *`,
        [cleanEmail, displayName || 'Google User', null]
      );
      user = newUserRes.rows[0];
    } else {
      user = userResult.rows[0];
    }

    // 2. Issue JWT Token
    const tokenPayload = { userId: user.id, email: user.email, phone: user.phone_number || '' };
    const accessToken = (req.server as any).jwt.sign(tokenPayload, { expiresIn: '15d' });

    // Auto-link team_members with this user_id if invited previously & record online login
    await ensureTeamPresenceSchema(pool);
    await pool.query(
      `UPDATE team_members
       SET user_id = $1
       WHERE LOWER(email) = $2 AND user_id IS NULL`,
      [user.id, cleanEmail]
    );
    await recordTeamMemberLogin(pool, user.id, '', cleanEmail);

    // 3. Fetch Owned Businesses
    const ownedRes = await pool.query(
      `SELECT b.*, 'Owner' as user_role, true as is_owner
       FROM business_profile b 
       WHERE b.owner_id = $1 
       ORDER BY b.created_at DESC`,
      [user.id]
    );

    // 4. Fetch Active & Pending Member Businesses (exclude rejected)
    const memberRes = await pool.query(
      `SELECT b.*, tm.id as team_member_id, COALESCE(tm.invite_status, 'accepted') as invite_status,
              tm.name as member_name, COALESCE(r.name, 'Staff') as user_role, false as is_owner,
              COALESCE(r.access_sales, 1) as access_sales,
              COALESCE(r.access_purchase, 1) as access_purchase,
              COALESCE(r.access_inventory, 1) as access_inventory,
              COALESCE(r.access_reports, 0) as access_reports,
              COALESCE(r.access_admin, 0) as access_admin,
              COALESCE(r.access_party_details, 1) as access_party_details
       FROM team_members tm
       JOIN business_profile b ON tm.business_id = b.id
       LEFT JOIN roles r ON tm.role_id = r.id
       WHERE (tm.user_id = $1 OR LOWER(tm.email) = $2)
         AND tm.is_active = 1
         AND COALESCE(tm.invite_status, 'pending') <> 'rejected'
       ORDER BY tm.created_at DESC`,
      [user.id, cleanEmail]
    );

    const ownedIds = new Set(ownedRes.rows.map((r: any) => r.id));
    const allRows = [
      ...ownedRes.rows,
      ...memberRes.rows.filter((r: any) => !ownedIds.has(r.id))
    ];

    return reply.send({
      success: true,
      message: 'Google authentication successful',
      accessToken,
      user: {
        id: user.id,
        phoneNumber: user.phone_number || '',
        fullName: user.full_name,
        email: user.email,
        createdAt: user.created_at
      },
      hasCreatedBusiness: allRows.length > 0,
      businesses: allRows.map((b: any) => ({
        id: b.id,
        businessName: b.business_name,
        ownerName: b.owner_name,
        gstNumber: b.gst_number,
        businessType: b.business_type,
        businessCategory: b.business_category,
        phone1: b.phone1,
        email: b.email,
        address: b.address,
        state: b.state,
        userRole: b.user_role || (b.is_owner ? 'Owner' : 'Staff'),
        isOwner: b.is_owner === true,
        teamMemberId: b.is_owner ? null : (b.team_member_id || null),
        inviteStatus: b.is_owner ? 'accepted' : (b.invite_status || 'pending'),
        permissions: b.is_owner
          ? {
              accessSales: true,
              accessPurchase: true,
              accessInventory: true,
              accessReports: true,
              accessAdmin: true,
              accessPartyDetails: true
            }
          : {
              accessSales: b.access_sales === 1,
              accessPurchase: b.access_purchase === 1,
              accessInventory: b.access_inventory === 1,
              accessReports: b.access_reports === 1,
              accessAdmin: b.access_admin === 1,
              accessPartyDetails: b.access_party_details === 1
            }
      }))
    });
  } catch (error: any) {
    console.error('Google Auth Error:', error);
    return reply.status(500).send({ success: false, message: error?.message || 'Google authentication failed.' });
  }
}

export async function appleAuthHandler(req: FastifyRequest, reply: FastifyReply) {
  try {
    const { appleUserId, email, displayName, idToken, mode } = req.body as {
      appleUserId?: string;
      email?: string;
      displayName?: string;
      idToken?: string;
      mode?: string; // 'signup' | 'login'
    };

    if (!appleUserId && !email) {
      return reply.status(400).send({ success: false, message: 'Apple user identifier or email is required.' });
    }

    const pool = getDbPool();
    await pool.query(`ALTER TABLE users ADD COLUMN IF NOT EXISTS apple_user_id VARCHAR(255)`);

    const cleanAppleId = (appleUserId || '').trim();
    const cleanEmail = (email && email.trim().length > 0 ? email.trim().toLowerCase() : '') ||
      (cleanAppleId ? `${cleanAppleId.toLowerCase()}@privaterelay.appleid.com` : '');

    // 1. Lookup existing user by apple_user_id first, then by email
    let userResult = cleanAppleId
      ? await pool.query('SELECT * FROM users WHERE apple_user_id = $1 OR LOWER(email) = $2 LIMIT 1', [cleanAppleId, cleanEmail])
      : await pool.query('SELECT * FROM users WHERE LOWER(email) = $1 LIMIT 1', [cleanEmail]);

    let user;
    let isNewUser = false;

    if (userResult.rows.length === 0) {
      isNewUser = true;
      try {
        await pool.query("UPDATE users SET phone_number = NULL WHERE phone_number = ''");
      } catch (_) {}

      const newUserRes = await pool.query(
        `INSERT INTO users (email, full_name, phone_number, apple_user_id) VALUES ($1, $2, $3, $4) RETURNING *`,
        [cleanEmail, (displayName && displayName.trim().length > 0) ? displayName.trim() : 'Apple User', null, cleanAppleId || null]
      );
      user = newUserRes.rows[0];
    } else {
      user = userResult.rows[0];
      // Backfill apple_user_id or displayName if missing
      const updatedAppleId = user.apple_user_id || cleanAppleId || null;
      const updatedName = (displayName && displayName.trim().length > 0 && (!user.full_name || user.full_name === 'Apple User'))
        ? displayName.trim()
        : user.full_name;
      if (updatedAppleId !== user.apple_user_id || updatedName !== user.full_name) {
        const upd = await pool.query(
          `UPDATE users SET apple_user_id = $1, full_name = $2 WHERE id = $3 RETURNING *`,
          [updatedAppleId, updatedName, user.id]
        );
        user = upd.rows[0];
      }
    }

    // 2. Issue JWT Token
    const tokenPayload = { userId: user.id, email: user.email, phone: user.phone_number || '' };
    const accessToken = (req.server as any).jwt.sign(tokenPayload, { expiresIn: '15d' });

    // 3. Auto-link team_members & record online login
    await ensureTeamPresenceSchema(pool);
    await pool.query(
      `UPDATE team_members
       SET user_id = $1
       WHERE LOWER(email) = $2 AND user_id IS NULL`,
      [user.id, cleanEmail]
    );
    await recordTeamMemberLogin(pool, user.id, '', cleanEmail);

    // 4. Fetch Owned & Member Businesses
    const ownedRes = await pool.query(
      `SELECT b.*, 'Owner' as user_role, true as is_owner
       FROM business_profile b
       WHERE b.owner_id = $1
       ORDER BY b.created_at DESC`,
      [user.id]
    );

    const memberRes = await pool.query(
      `SELECT b.*, tm.id as team_member_id, COALESCE(tm.invite_status, 'accepted') as invite_status,
              tm.name as member_name, COALESCE(r.name, 'Staff') as user_role, false as is_owner,
              COALESCE(r.access_sales, 1) as access_sales,
              COALESCE(r.access_purchase, 1) as access_purchase,
              COALESCE(r.access_inventory, 1) as access_inventory,
              COALESCE(r.access_reports, 0) as access_reports,
              COALESCE(r.access_admin, 0) as access_admin,
              COALESCE(r.access_party_details, 1) as access_party_details
       FROM team_members tm
       JOIN business_profile b ON tm.business_id = b.id
       LEFT JOIN roles r ON tm.role_id = r.id
       WHERE (tm.user_id = $1 OR LOWER(tm.email) = $2)
         AND tm.is_active = 1
         AND COALESCE(tm.invite_status, 'pending') <> 'rejected'
       ORDER BY tm.created_at DESC`,
      [user.id, cleanEmail]
    );

    const ownedIds = new Set(ownedRes.rows.map((r: any) => r.id));
    const allRows = [
      ...ownedRes.rows,
      ...memberRes.rows.filter((r: any) => !ownedIds.has(r.id))
    ];

    return reply.send({
      success: true,
      isNewUser,
      mode: mode || (isNewUser ? 'signup' : 'login'),
      message: isNewUser ? 'Apple account created successfully' : 'Apple sign in successful',
      accessToken,
      user: {
        id: user.id,
        phoneNumber: user.phone_number || '',
        fullName: user.full_name,
        email: user.email,
        createdAt: user.created_at
      },
      hasCreatedBusiness: allRows.length > 0,
      businesses: allRows.map((b: any) => ({
        id: b.id,
        businessName: b.business_name,
        ownerName: b.owner_name,
        gstNumber: b.gst_number,
        businessType: b.business_type,
        businessCategory: b.business_category,
        phone1: b.phone1,
        email: b.email,
        address: b.address,
        state: b.state,
        userRole: b.user_role || (b.is_owner ? 'Owner' : 'Staff'),
        isOwner: b.is_owner === true,
        teamMemberId: b.is_owner ? null : (b.team_member_id || null),
        inviteStatus: b.is_owner ? 'accepted' : (b.invite_status || 'pending'),
        permissions: b.is_owner
          ? {
              accessSales: true,
              accessPurchase: true,
              accessInventory: true,
              accessReports: true,
              accessAdmin: true,
              accessPartyDetails: true
            }
          : {
              accessSales: b.access_sales === 1,
              accessPurchase: b.access_purchase === 1,
              accessInventory: b.access_inventory === 1,
              accessReports: b.access_reports === 1,
              accessAdmin: b.access_admin === 1,
              accessPartyDetails: b.access_party_details === 1
            }
      }))
    });
  } catch (error: any) {
    console.error('Apple Auth Error:', error);
    return reply.status(500).send({ success: false, message: error?.message || 'Apple authentication failed.' });
  }
}

export async function logoutHandler(req: FastifyRequest, reply: FastifyReply) {
  try {
    await req.jwtVerify();
    const user = (req as any).user;
    if (user?.userId) {
      const pool = getDbPool();
      await ensureTeamPresenceSchema(pool);
      const updated = await pool.query(
        `UPDATE team_members
         SET is_online = 0, last_logout_at = CURRENT_TIMESTAMP
         WHERE user_id = $1 AND COALESCE(invite_status, 'accepted') = 'accepted'
         RETURNING id, business_id`,
        [user.userId]
      );
      for (const row of updated.rows) {
        await pool.query(
          `INSERT INTO team_member_sessions (business_id, team_member_id, user_id, event_type, device_info)
           VALUES ($1, $2, $3, 'LOGOUT', 'Mobile App Logout')`,
          [row.business_id, row.id, user.userId]
        );
      }
    }
    return reply.send({ success: true, message: 'Logged out successfully.' });
  } catch (error: any) {
    return reply.send({ success: true, message: 'Session cleared.' });
  }
}

export async function deleteAccountHandler(req: FastifyRequest, reply: FastifyReply) {
  const pool = getDbPool();
  const client = await pool.connect();

  try {
    await req.jwtVerify();
    const user = (req as any).user;
    if (!user || !user.userId) {
      client.release();
      return reply.status(401).send({ success: false, message: 'Unauthorized.' });
    }

    await client.query('BEGIN');

    // Remove team memberships & sessions tied to this user
    await client.query(`DELETE FROM team_member_sessions WHERE user_id = $1`, [user.userId]).catch(() => {});
    await client.query(`DELETE FROM team_members WHERE user_id = $1`, [user.userId]);

    // Delete all owned businesses (cascades to items, parties, orders, payments, roles, etc.)
    await client.query(`DELETE FROM business_profile WHERE owner_id = $1`, [user.userId]);

    // Delete the user record
    await client.query(`DELETE FROM users WHERE id = $1`, [user.userId]);

    await client.query('COMMIT');
    client.release();

    return reply.send({
      success: true,
      message: 'Account and all associated businesses deleted permanently.',
    });
  } catch (error: any) {
    await client.query('ROLLBACK').catch(() => {});
    client.release();
    console.error('Delete Account Error:', error);
    return reply.status(500).send({
      success: false,
      message: error?.message || 'Failed to delete account.',
    });
  }
}
