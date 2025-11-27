import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from 'jsr:@supabase/supabase-js@2';
import * as jose from "https://deno.land/x/jose@v4.14.4/index.ts";

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type'
};

// FCM Service Account JSON
const SERVICE_ACCOUNT = JSON.parse(Deno.env.get("FCM_SERVICE_ACCOUNT_JSON") || "{}");

Deno.serve(async (req) => {
  // Handle CORS preflight requests
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const supabaseClient = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
    );

    const { rideId } = await req.json();

    if (!rideId) {
      return new Response(
        JSON.stringify({ error: 'rideId is required' }),
        {
          status: 400,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' }
        }
      );
    }

    console.log(`📬 Processing notifications for ride: ${rideId}`);

    // Get ride details
    const { data: ride, error: rideError } = await supabaseClient
      .from('ride_requests')
      .select('*, rider_id, pickup_address, destination_address, estimated_fare, distance_km')
      .eq('id', rideId)
      .single();

    if (rideError || !ride) {
      console.error('Error fetching ride:', rideError);
      return new Response(
        JSON.stringify({ error: 'Ride not found' }),
        {
          status: 404,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' }
        }
      );
    }

    // Get attempted_drivers list
    const attemptedDrivers = ride.attempted_drivers || [];
    
    if (attemptedDrivers.length === 0) {
      console.log('No attempted drivers found for this ride');
      return new Response(
        JSON.stringify({ success: true, message: 'No attempted drivers to notify' }),
        {
          headers: { ...corsHeaders, 'Content-Type': 'application/json' }
        }
      );
    }

    console.log(`📋 Found ${attemptedDrivers.length} attempted drivers: ${attemptedDrivers.join(', ')}`);

    // Get rider information
    const { data: rider } = await supabaseClient
      .from('profiles')
      .select('full_name')
      .eq('id', ride.rider_id)
      .single();

    const riderName = rider?.full_name || 'Unknown Rider';

    // Get driver information for each attempted driver
    const { data: drivers } = await supabaseClient
      .from('profiles')
      .select('id, full_name, fcm_token')
      .in('id', attemptedDrivers);

    if (!drivers || drivers.length === 0) {
      console.log('No driver profiles found');
      return new Response(
        JSON.stringify({ success: true, message: 'No driver profiles found' }),
        {
          headers: { ...corsHeaders, 'Content-Type': 'application/json' }
        }
      );
    }

    console.log(`👥 Found ${drivers.length} driver profiles`);

    // Create notifications for each driver
    const notifications = [];
    const notificationPromises = [];

    for (const driver of drivers) {
      // Check if notification already exists for this ride and driver
      const { data: existingNotification } = await supabaseClient
        .from('notifications')
        .select('id')
        .eq('ride_id', rideId)
        .eq('user_id', driver.id)
        .eq('type', 'ride_request')
        .single();

      if (existingNotification) {
        console.log(`⏭️  Notification already exists for driver ${driver.id} and ride ${rideId}`);
        continue;
      }

      // Create notification in database
      const notificationData = {
        user_id: driver.id,
        ride_id: rideId,
        title: '🚗 New Ride Request',
        body: `From ${riderName}: ${ride.pickup_address} → ${ride.destination_address} (€${ride.estimated_fare})`,
        type: 'ride_request',
        status: 'pending',
        created_at: new Date().toISOString()
      };

      notifications.push(notificationData);

      // Insert notification
      const { data: notification, error: notifError } = await supabaseClient
        .from('notifications')
        .insert(notificationData)
        .select()
        .single();

      if (notifError) {
        console.error(`❌ Error creating notification for driver ${driver.id}:`, notifError);
        continue;
      }

      console.log(`✅ Created notification for driver ${driver.id}`);

      // Send FCM notification if driver has FCM token
      if (driver.fcm_token) {
        notificationPromises.push(
          sendFCMNotification(driver, ride, riderName, notification.id)
        );
      } else {
        console.log(`⚠️  Driver ${driver.id} has no FCM token`);
      }
    }

    // Send all FCM notifications in parallel
    await Promise.all(notificationPromises);

    return new Response(
      JSON.stringify({
        success: true,
        message: `Created ${notifications.length} notifications for ${attemptedDrivers.length} drivers`
      }),
      {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' }
      }
    );

  } catch (error) {
    console.error('Error in notify-attempted-drivers:', error);
    return new Response(
      JSON.stringify({ error: error.message }),
      {
        status: 500,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' }
      }
    );
  }
});

// Send FCM notification
async function sendFCMNotification(driver: any, ride: any, riderName: string, notificationId: string) {
  try {
    console.log(`📱 Sending FCM notification to driver: ${driver.id} (${driver.full_name})`);

    // Get FCM access token
    const accessToken = await getAccessToken();

    // Build FCM message
    const fcmMessage = {
      message: {
        token: driver.fcm_token,
        notification: {
          title: "🚗 New Ride Request",
          body: `From ${riderName}: ${ride.pickup_address} → ${ride.destination_address} (€${ride.estimated_fare})`
        },
        data: {
          type: "ride_request",
          rideId: String(ride.id),
          userId: String(driver.id),
          pickupAddress: ride.pickup_address,
          destinationAddress: ride.destination_address,
          fare: String(ride.estimated_fare),
          distance: String(ride.distance_km || 0),
          riderName: riderName,
          notificationId: notificationId
        },
        android: {
          priority: "high",
          direct_boot_ok: true,
          notification: {
            sound: "default",
            click_action: "FLUTTER_NOTIFICATION_CLICK",
            notification_priority: "PRIORITY_MAX",
            visibility: "PUBLIC",
            channel_id: "ride_requests"
          }
        },
        apns: {
          headers: {
            "apns-priority": "10"
          },
          payload: {
            aps: {
              alert: {
                title: "🚗 New Ride Request",
                body: `From ${riderName}: ${ride.pickup_address} → ${ride.destination_address} (€${ride.estimated_fare})`
              },
              sound: "default",
              badge: 1
            }
          }
        }
      }
    };

    // Send FCM
    const fcmRes = await fetch(
      `https://fcm.googleapis.com/v1/projects/${SERVICE_ACCOUNT.project_id}/messages:send`,
      {
        method: "POST",
        headers: {
          "Authorization": `Bearer ${accessToken}`,
          "Content-Type": "application/json"
        },
        body: JSON.stringify(fcmMessage)
      }
    );

    if (!fcmRes.ok) {
      const errorText = await fcmRes.text();
      console.error(`❌ Failed to send FCM notification: ${fcmRes.status} ${errorText}`);
      
      // Update notification status to failed
      const supabaseClient = createClient(
        Deno.env.get('SUPABASE_URL') ?? '',
        Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
      );
      
      await supabaseClient
        .from('notifications')
        .update({
          status: 'failed',
          error_message: `FCM error: ${fcmRes.status} ${errorText}`
        })
        .eq('id', notificationId);
    } else {
      const result = await fcmRes.json();
      console.log(`✅ FCM notification sent successfully to driver ${driver.id}:`, result.name);
      
      // Update notification status to sent
      const supabaseClient = createClient(
        Deno.env.get('SUPABASE_URL') ?? '',
        Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
      );
      
      await supabaseClient
        .from('notifications')
        .update({
          status: 'sent',
          sent_at: new Date().toISOString()
        })
        .eq('id', notificationId);
    }

    // Rate limiting: Wait 200ms between FCM calls
    await new Promise((resolve) => setTimeout(resolve, 200));
  } catch (error) {
    console.error('Error sending FCM notification:', error);
    
    // Update notification status to failed
    const supabaseClient = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
    );
    
    await supabaseClient
      .from('notifications')
      .update({
        status: 'failed',
        error_message: error.message
      })
      .eq('id', notificationId);
  }
}

// Helper: get OAuth2 access token for FCM HTTP v1 API
async function getAccessToken() {
  const iat = Math.floor(Date.now() / 1000);
  const exp = iat + 3600;
  
  const jwt = await new jose.SignJWT({
    iss: SERVICE_ACCOUNT.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat,
    exp
  })
    .setProtectedHeader({
      alg: "RS256",
      typ: "JWT"
    })
    .sign(await jose.importPKCS8(SERVICE_ACCOUNT.private_key, "RS256"));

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

