// Sample calls from a made-up streaming app, Streamly. No real company's domains.

export type Call = {
  time: string;
  status: number;
  method: string;
  host: string;
  path: string;
  ms: string;
  tag?: string;
  override?: boolean;
};

const c = (time: string, status: number, method: string, host: string, path: string, ms: string, tag?: string): Call => ({
  time,
  status,
  method,
  host,
  path,
  ms,
  tag,
});

/** The calls that stream into Traffic when the app arrives. */
export const homeCalls: Call[] = [
  c('10:42:07', 200, 'GET', 'api.streamly.app', '/v2/home', '142 ms', 'iPhone 17 Pro'),
  c('10:42:07', 200, 'POST', 'api.streamly.app', '/graphql · GetUserProfile', '88 ms', 'iPhone 17 Pro'),
  c('10:42:08', 200, 'GET', 'cdn.streamly.app', '/posters/9f2c1a.jpg', '36 ms', 'iPhone 17 Pro'),
  c('10:42:08', 204, 'POST', 'events.streamly.app', '/collect', '21 ms', 'iPhone 17 Pro'),
  c('10:42:09', 200, 'GET', 'api.streamly.app', '/v2/rails/continue-watching', '118 ms', 'iPhone 17 Pro'),
  c('10:42:09', 200, 'GET', 'cdn.streamly.app', '/posters/77b0de.jpg', '41 ms', 'iPhone 17 Pro'),
  c('10:42:10', 200, 'POST', 'api.streamly.app', '/graphql · GetRecommendations', '164 ms', 'iPhone 17 Pro'),
  c('10:42:11', 200, 'GET', 'api.streamly.app', '/v2/watch-history', '97 ms', 'iPhone 17 Pro'),
  c('10:42:11', 200, 'GET', 'cdn.streamly.app', '/artwork/hero-4k.webp', '212 ms', 'iPhone 17 Pro'),
  c('10:42:12', 204, 'POST', 'events.streamly.app', '/collect', '19 ms', 'iPhone 17 Pro'),
  c('10:42:14', 200, 'GET', 'api.streamly.app', '/v2/search?q=ocean', '131 ms', 'iPhone 17 Pro'),
  c('10:42:15', 304, 'GET', 'api.streamly.app', '/v2/profile/avatar', '12 ms', 'iPhone 17 Pro'),
  c('10:42:15', 200, 'POST', 'api.streamly.app', '/graphql · GetEpisodes', '143 ms', 'iPhone 17 Pro'),
  c('10:42:16', 401, 'GET', 'api.streamly.app', '/v2/entitlements', '58 ms', 'iPhone 17 Pro'),
  c('10:42:17', 200, 'GET', 'cdn.streamly.app', '/posters/0c41e2.jpg', '33 ms', 'iPhone 17 Pro'),
  c('10:42:17', 204, 'POST', 'events.streamly.app', '/collect', '24 ms', 'iPhone 17 Pro'),
];

/** The index of the watch-history call in homeCalls, the one that gets an override. */
export const WATCH_HISTORY = 7;

/** Calls from each simulator once Pigeon has set them up. */
export const simulatorCalls: Call[] = [
  c('10:44:02', 200, 'GET', 'api.streamly.app', '/v2/home', '139 ms', 'iPhone 17 Pro'),
  c('10:44:02', 200, 'GET', 'api.streamly.app', '/v2/home?layout=tablet', '151 ms', 'iPad Air'),
  c('10:44:03', 200, 'POST', 'api.streamly.app', '/graphql · GetUserProfile', '84 ms', 'Apple TV 4K'),
  c('10:44:03', 200, 'GET', 'cdn.streamly.app', '/posters/9f2c1a.jpg', '31 ms', 'iPad Air'),
  c('10:44:04', 204, 'POST', 'events.streamly.app', '/collect', '22 ms', 'iPhone 17 Pro'),
  c('10:44:04', 200, 'GET', 'api.streamly.app', '/v2/rails/top-picks', '122 ms', 'Apple TV 4K'),
  c('10:44:05', 200, 'GET', 'cdn.streamly.app', '/artwork/hero-4k.webp', '208 ms', 'Apple TV 4K'),
  c('10:44:05', 200, 'GET', 'api.streamly.app', '/v2/watch-history', '95 ms', 'iPad Air'),
];

export const iphoneCalls: Call[] = [
  c('10:46:21', 200, 'GET', 'api.streamly.app', '/v2/home', '147 ms', 'iPhone'),
  c('10:46:21', 200, 'POST', 'api.streamly.app', '/graphql · GetUserProfile', '91 ms', 'iPhone'),
  c('10:46:22', 200, 'GET', 'cdn.streamly.app', '/posters/9f2c1a.jpg', '44 ms', 'iPhone'),
  c('10:46:22', 204, 'POST', 'events.streamly.app', '/collect', '26 ms', 'iPhone'),
  c('10:46:23', 200, 'GET', 'api.streamly.app', '/v2/rails/continue-watching', '126 ms', 'iPhone'),
  c('10:46:24', 200, 'GET', 'cdn.streamly.app', '/posters/77b0de.jpg', '39 ms', 'iPhone'),
];

export const tvCalls: Call[] = [
  c('10:48:40', 200, 'GET', 'api.streamly.app', '/v2/home?layout=tv', '156 ms', 'Apple TV'),
  c('10:48:40', 200, 'POST', 'api.streamly.app', '/graphql · GetUserProfile', '86 ms', 'Apple TV'),
  c('10:48:41', 200, 'GET', 'cdn.streamly.app', '/artwork/hero-4k.webp', '231 ms', 'Apple TV'),
  c('10:48:41', 204, 'POST', 'events.streamly.app', '/collect', '23 ms', 'Apple TV'),
  c('10:48:42', 200, 'GET', 'api.streamly.app', '/v2/rails/top-picks', '119 ms', 'Apple TV'),
  c('10:48:43', 200, 'GET', 'cdn.streamly.app', '/posters/0c41e2.jpg', '35 ms', 'Apple TV'),
];

/** The call that the override answers. */
export const overriddenCall: Call = {
  ...c('10:51:09', 500, 'GET', 'api.streamly.app', '/v2/watch-history', '3.0 s', 'iPhone 17 Pro'),
  override: true,
};

export const watchHistoryBody = `{
  "items": [
    { "id": "ep_2041", "title": "Tides", "progress": 0.42 },
    { "id": "ep_1187", "title": "Harbour Lights", "progress": 0.9 }
  ],
  "next": null,
  "complete": false
}`;

export const overrideBody = `{
  "error": "internal",
  "message": "Watch history is unavailable",
  "retryAfter": 30
}`;

export const curlText =
  `curl -X POST https://api.streamly.app/graphql -H 'Content-Type: application/json' -d '{"operationName":"GetUserProfile"}'`;

export const requestBody = `{
  "operationName": "GetUserProfile",
  "variables": { "id": "u_1024" }
}`;

export const responseBody = `{
  "data": {
    "user": {
      "id": "u_1024",
      "name": "Sam Rivera",
      "plan": "family",
      "profiles": 3,
      "kidsMode": false
    }
  }
}`;

export const QR_URL = 'http://192.168.1.24:9090/';
export const TV_URL = 'http://192.168.1.24:9090/tv';
