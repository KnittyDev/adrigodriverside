import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import * as jose from "https://deno.land/x/jose@v4.14.4/index.ts";

// Supabase client (service role)
const supabase = createClient(Deno.env.get("SUPABASE_URL"), Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"));

// FCM Service Account JSON
const SERVICE_ACCOUNT = JSON.parse(Deno.env.get("FCM_SERVICE_ACCOUNT_JSON"));

// Helper: get OAuth2 access token for FCM HTTP v1 API
async function getAccessToken() {
  const iat = Math.floor(Date.now() / 1000);
  const exp = iat + 3600; // 1 hour
  const jwt = await new jose.SignJWT({
    iss: SERVICE_ACCOUNT.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat,
    exp
  }).setProtectedHeader({
    alg: "RS256",
    typ: "JWT"
  }).sign(await jose.importPKCS8(SERVICE_ACCOUNT.private_key, "RS256"));

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: {
      "Content-Type": "application/x-www-form-urlencoded"
    },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt
    })
  });
  const data = await res.json();
  return data.access_token;
}

Deno.serve(async (req) => {
  try {
    // Check for authorization (from cron job or admin)
    const authHeader = req.headers.get('Authorization');
    // Allow if service role key is provided
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return new Response(JSON.stringify({
        error: 'Unauthorized'
      }), {
        status: 401,
        headers: {
          'Content-Type': 'application/json'
        }
      });
    }

    const { campaign_type } = await req.json();
    if (!campaign_type || !['weekend', 'periodic'].includes(campaign_type)) {
      return new Response(JSON.stringify({
        error: 'Invalid campaign_type. Must be "weekend" or "periodic"'
      }), {
        status: 400,
        headers: {
          'Content-Type': 'application/json'
        }
      });
    }

    console.log(`🚀 Starting ${campaign_type} marketing notification campaign...`);

    // Get active template for this campaign type
    const { data: template, error: templateError } = await supabase
      .from('notification_templates')
      .select('*')
      .eq('type', campaign_type)
      .eq('is_active', true)
      .order('priority', { ascending: false })
      .limit(1)
      .maybeSingle();

    if (templateError || !template) {
      console.error('❌ Error fetching template:', templateError);
      return new Response(JSON.stringify({
        error: 'No active template found for this campaign type'
      }), {
        status: 404,
        headers: {
          'Content-Type': 'application/json'
        }
      });
    }

    // Create campaign record
    const { data: campaign, error: campaignError } = await supabase
      .from('notification_campaigns')
      .insert({
        template_id: template.id,
        campaign_type: campaign_type,
        status: 'processing',
        started_at: new Date().toISOString()
      })
      .select()
      .single();

    if (campaignError || !campaign) {
      console.error('❌ Error creating campaign:', campaignError);
      return new Response(JSON.stringify({
        error: 'Failed to create campaign'
      }), {
        status: 500,
        headers: {
          'Content-Type': 'application/json'
        }
      });
    }

    // Get target users based on campaign type
    let users = [];
    
    if (campaign_type === 'periodic') {
      // For periodic: users who haven't received notification in last 2 days
      const twoDaysAgo = new Date();
      twoDaysAgo.setDate(twoDaysAgo.getDate() - 2);
      const twoDaysAgoISO = twoDaysAgo.toISOString();
      
      console.log(`🔍 Looking for users with last_marketing_notification_sent < ${twoDaysAgoISO} or NULL`);
      
      // Query 1: Users with NULL last_marketing_notification_sent
      const { data: usersWithNull, error: nullError } = await supabase
        .from('profiles')
        .select('id, fcm_token, role')
        .eq('marketing_notifications_enabled', true)
        .not('fcm_token', 'is', null)
        .eq('role', 'rider')
        .is('last_marketing_notification_sent', null);
      
      if (nullError) {
        console.error('❌ Error fetching users with NULL:', nullError);
      } else {
        console.log(`📊 Found ${usersWithNull?.length || 0} users with NULL last_marketing_notification_sent`);
        if (usersWithNull) {
          users.push(...usersWithNull);
        }
      }
      
      // Query 2: Users with last_marketing_notification_sent < twoDaysAgo
      const { data: usersWithOldDate, error: oldDateError } = await supabase
        .from('profiles')
        .select('id, fcm_token, role')
        .eq('marketing_notifications_enabled', true)
        .not('fcm_token', 'is', null)
        .eq('role', 'rider')
        .lt('last_marketing_notification_sent', twoDaysAgoISO);
      
      if (oldDateError) {
        console.error('❌ Error fetching users with old date:', oldDateError);
      } else {
        console.log(`📊 Found ${usersWithOldDate?.length || 0} users with last_marketing_notification_sent < ${twoDaysAgoISO}`);
        if (usersWithOldDate) {
          // Remove duplicates (in case a user appears in both queries)
          const existingIds = new Set(users.map(u => u.id));
          users.push(...usersWithOldDate.filter(u => !existingIds.has(u.id)));
        }
      }
    } else {
      // For weekend: all eligible users
      const { data: allUsers, error: usersError } = await supabase
        .from('profiles')
        .select('id, fcm_token, role')
        .eq('marketing_notifications_enabled', true)
        .not('fcm_token', 'is', null)
        .eq('role', 'rider');
      
      if (usersError) {
        console.error('❌ Error fetching users:', usersError);
        await supabase
          .from('notification_campaigns')
          .update({
            status: 'failed',
            error_message: usersError.message,
            completed_at: new Date().toISOString()
          })
          .eq('id', campaign.id);
        return new Response(JSON.stringify({
          error: 'Failed to fetch users'
        }), {
          status: 500,
          headers: {
            'Content-Type': 'application/json'
          }
        });
      }
      
      users = allUsers || [];
    }

    if (users.length === 0) {
      console.log('ℹ️ No eligible users found');
      await supabase
        .from('notification_campaigns')
        .update({
          status: 'completed',
          target_user_count: 0,
          sent_count: 0,
          completed_at: new Date().toISOString()
        })
        .eq('id', campaign.id);
      return new Response(JSON.stringify({
        message: 'No eligible users found',
        sent: 0
      }), {
        status: 200,
        headers: {
          'Content-Type': 'application/json'
        }
      });
    }

    console.log(`📊 Found ${users.length} eligible users`);

    // Update campaign with target count
    await supabase
      .from('notification_campaigns')
      .update({
        target_user_count: users.length
      })
      .eq('id', campaign.id);

    // Get access token
    const accessToken = await getAccessToken();
    let sentCount = 0;
    let failedCount = 0;
    const errors = [];

    // Send notifications in batches to avoid rate limits
    const batchSize = 10;
    for (let i = 0; i < users.length; i += batchSize) {
      const batch = users.slice(i, i + batchSize);
      await Promise.all(batch.map(async (user) => {
        try {
          // Determine user's language (default to 'en')
          // TODO: Add language preference to profiles table if needed
          const userLang = 'en'; // Default, can be enhanced later
          
          // Get title and body based on language
          const titleKey = `title_${userLang}`;
          const bodyKey = `body_${userLang}`;
          const title = template[titleKey] || template.title_en;
          const body = template[bodyKey] || template.body_en;

          // Create notification record
          const { data: notification, error: notifError } = await supabase
            .from('notifications')
            .insert({
              user_id: user.id,
              title: title,
              body: body,
              type: 'marketing',
              status: 'pending'
            })
            .select()
            .single();

          if (notifError || !notification) {
            console.error(`❌ Error creating notification for user ${user.id}:`, notifError);
            failedCount++;
            errors.push(`User ${user.id}: ${notifError?.message || 'Unknown error'}`);
            return;
          }

          // Send FCM notification
          const fcmRes = await fetch(
            `https://fcm.googleapis.com/v1/projects/${SERVICE_ACCOUNT.project_id}/messages:send`,
            {
              method: "POST",
              headers: {
                "Authorization": `Bearer ${accessToken}`,
                "Content-Type": "application/json"
              },
              body: JSON.stringify({
                message: {
                  token: user.fcm_token,
                  notification: {
                    title: title,
                    body: body
                  },
                  data: {
                    type: 'marketing',
                    notificationId: notification.id,
                    campaignType: campaign_type,
                    campaignId: campaign.id
                  },
                  android: {
                    notification: {
                      icon: "ic_notification",
                      color: "#99CFCF",
                      sound: "default"
                    }
                  },
                  apns: {
                    payload: {
                      aps: {
                        sound: "default",
                        badge: 1
                      }
                    }
                  }
                }
              })
            }
          );

          if (fcmRes.ok) {
            const result = await fcmRes.json();
            console.log(`✅ FCM send success for user ${user.id}:`, result);
            
            // Update notification status
            await supabase
              .from('notifications')
              .update({
                status: 'sent',
                sent_at: new Date().toISOString()
              })
              .eq('id', notification.id);
            
            // Update user's last_marketing_notification_sent
            await supabase
              .from('profiles')
              .update({
                last_marketing_notification_sent: new Date().toISOString()
              })
              .eq('id', user.id);
            
            sentCount++;
            console.log(`✅ Sent notification to user ${user.id}`);
          } else {
            const errorText = await fcmRes.text();
            console.error(`❌ FCM error for user ${user.id}:`, errorText);
            await supabase
              .from('notifications')
              .update({
                status: 'failed',
                error_message: errorText
              })
              .eq('id', notification.id);
            failedCount++;
            errors.push(`User ${user.id}: FCM error`);
          }
        } catch (error) {
          console.error(`❌ Error processing user ${user.id}:`, error);
          failedCount++;
          errors.push(`User ${user.id}: ${error}`);
        }
      }));

      // Small delay between batches to avoid rate limits
      if (i + batchSize < users.length) {
        await new Promise((resolve) => setTimeout(resolve, 1000));
      }
    }

    // Update campaign with results
    await supabase
      .from('notification_campaigns')
      .update({
        status: 'completed',
        sent_count: sentCount,
        failed_count: failedCount,
        error_message: errors.length > 0 ? errors.slice(0, 5).join('; ') : null,
        completed_at: new Date().toISOString()
      })
      .eq('id', campaign.id);

    console.log(`✅ Campaign completed: ${sentCount} sent, ${failedCount} failed`);

    return new Response(JSON.stringify({
      success: true,
      campaign_id: campaign.id,
      sent: sentCount,
      failed: failedCount,
      total: users.length
    }), {
      status: 200,
      headers: {
        'Content-Type': 'application/json'
      }
    });
  } catch (error) {
    console.error('❌ Unexpected error:', error);
    return new Response(JSON.stringify({
      error: String(error)
    }), {
      status: 500,
      headers: {
        'Content-Type': 'application/json'
      }
    });
  }
});

