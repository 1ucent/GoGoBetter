# 02 — Backend / account API (`app.phantomgogo.com`)

Recovered from `com.dt.smart.gogo.net.api.AppApi`, `HeadInterceptor`,
`com.digitech.lib_common.net.converter.motor.*` and the login/register view-models.

## 1. Hosts and client configuration

| Item | Value |
|---|---|
| REST base URL (`BuildConfig.BASE_URL`) | `https://app.phantomgogo.com` |
| H5 / web-view host (`BuildConfig.H5_HOST`) | `http://g5.aotos.asia` |
| Package / version | `com.dt.smart.gogo`, versionName `1.1.5`, versionCode `20261008` |
| HTTP client | OkHttp + Retrofit, persistent cookie jar, 10 MB disk cache |
| Auth header | `Authorization: Bearer <token>` — added by `HeadInterceptor` when the stored token is non-blank |
| Extra signing / encryption | **none**. `LoginRequest.encrypt()` / `RegisterRequest.encrypt()` / `SendSMSRequest.encrypt()` / `VerifyPhoneRequest.encrypt()` are no-ops (`return this`). `AppEncipher` holds an RSA-2048 key pair but no call site was found in the decompiled Java — treat it as dead code. |
| TLS | `SSLSocketClient` installs a **trust-all** `SSLSocketFactory` + `HostnameVerifier` (no pinning), so plain `requests`/`okhttp` works |

### Response envelope

`MotorResponseBodyConverter` reads exactly three JSON keys:

```json
{ "code": 200, "message": "ok", "data": { } }
```

* `code == 200` → success, the caller receives `data` only.
* anything else → `ApiException(code, message)`; the app shows `message` to the user.
* Note several endpoints return a bare `String` in `data` (ids, empty string, "true").

## 2. Token / session storage

| Where | Key | Content |
|---|---|---|
| MMKV (default) | `KEY_TOKEN` | bearer token string |
| MMKV | `KEY_USER` | serialized `User` JSON |
| MMKV | `KEY_LOGIN_USER` | last `LoginRequest` (remembered account) |
| SharedPreferences cookie store | `PersistentCookieJar` | cookies from `Set-Cookie` |

`Global.setToken(token)` writes MMKV and pushes it into a `LiveData`; `Global.getToken()` is what
`HeadInterceptor` reads on every request. There is no refresh-token endpoint: when the token expires
the app re-runs `user/login`.

`MobileDeviceId`/`deviceId` style headers are **not** sent; the only header is `Authorization`.

## 3. Endpoint catalogue

### 3.1 Accounts

| Method | Path | Body / query | Returns |
|---|---|---|---|
| `POST` | `user/login` | `LoginRequest` | `{token}` |
| `POST` | `user/logout` | `DeleteAccountRequest {email,name,phone}` | `String` (also used for "delete account") |
| `GET` | `user?version=1` | – | `User` |
| `PUT` | `user` | `ModifyUserRequest` | `String` |
| `POST` | `user/send-register-email` | `RegisterRequest {email,password,code,version}` | `String` |
| `POST` | `user/mobile/register` | `RegisterRequest {phone,password,code,version}` | `String` |
| `POST` | `user/verify/mobile` | `VerifyPhoneRequest {phone,code,version}` | `String` |
| `POST` | `user/sms/send` | `SendSMSRequest {phone,code(captcha),uuid,type,version}` | `String` |
| `GET` | `captchaImage` | – | `{img, uuid}` — `img` is **raw base64 JPEG** (no `data:` prefix), `uuid` identifies the captcha |
| `GET` | `user/send-forget-password-email/{email}` | – | `String` |
| `PUT` | `user/password/mobile` | `ModifyPwdByPhoneRequest {phone,code,password,version}` | `String` |
| `PUT` | `user/password/old` | `ModifyPwdRequest {oldPassword,password,version}` | `String` |

`LoginRequest` JSON: `{email, password, phone, code, type, version}` — only the fields relevant to
the chosen flow are set:

| Flow | Body the app builds |
|---|---|
| email + password | `{"email":"a@b.c","password":"…","type":1,"version":0}` |
| phone + SMS code | `{"phone":"+1555…","code":"123456","type":1,"version":0}` |

(`LoginAct` → `new LoginRequest(email, pwd, null, null, type=0→1, version=0)`,
`LoginVerifyAct` → `new LoginRequest(null, null, phone, code, 1, 0)`; both send `type = 1`.)

`RegisterRequest` for email: `{"email":"a@b.c","password":"…","version":0}` — no captcha, no SMS.
`SendSMSRequest`: `{"phone":"…","code":"<captcha text>","uuid":"<captcha uuid>","type":"2","version":0}`
— `type` is the **string** `"2"` in the login-by-SMS screen.

### 3.2 Scooters

| Method | Path | Body / query | Returns |
|---|---|---|---|
| `GET` | `bike/user/list` | – | `List<CarDevice>` bound to the account |
| `POST` | `bike/bluetooth/bind` | `BoundBikeRequest {modelCode,btTypeId,bt,img,carName}` | `String` (bike id) |
| `DELETE` | `bike/bind/{id}` | – | `String` |
| `GET` | `bike/car/name?ble=<MAC>` | – | `String` suggested name |
| `POST` | `bike/info` | `ModifyBikeRequest {id,carName,img,isSpeedLimit}` | `String` |
| `GET` | `bike/real/time/{bikeId}` | – | `RealTimeTripData` |
| `POST` | `bike/real/time` | `RealTimeTripData` | `String` |
| `GET` | `bike/model/info/list` | – | `List<BikeModelResult>` |
| `GET` | `model/{code}` | – | `BikeCoverResult {name,imgList[]}` |
| `GET` | `model/conf?modelId=` | – | `List<ModelConf>` (feature flags, gear list, light list) |
| `GET` | `model/instruction?modelId=&language=` | – | `BikeInstruction` (PDF url) |
| `GET` | `sys/version?computerModel=&bikeModel=` | – | `BikeVersionResult` (firmware) |
| `GET` | `bike/ctrl/{ctrlModeCode}` | – | `CtrlInfoResult` (controller info) |
| `POST` | `/unit/update` | `{"mac":"AA:BB:…"}` | `String` |

### 3.3 Trips, records, rewards

| Method | Path | Body / query | Returns |
|---|---|---|---|
| `POST` | `bike/track/not` | `List<List<HistoryRecord>>` (batches of trips) | `Boolean` |
| `GET` | `bike/track/not?date=&p=&l=` | paging | `PageResponse<NoTrackResult>` |
| `GET` | `bike/track/not/detail?date=<millis>` | – | `List<NoTrackPeriod>` |
| `GET` | `bike/track/not/recent?timeMillis=` | – | `List<NoTrackResult>` |
| `GET` | `bike/track/not/data` | – | `MedalData {mileage,ridingTime}` |
| `GET` | `bike/rank?p=&l=&sort=&date=&diffNum=` | – | `RankResult` |
| `GET` | `msg/list?p=&l=` | – | `PageResponse<SystemNew>` |
| `GET` | `msg/hot` | – | `SystemMessage` |
| `GET` | `msg/hot/clear?id=&type=` | – | `String` |
| `GET` | `msg/clear` | – | `String` |
| `DELETE` | `msg/{id}` | – | `String` |
| `POST` | `feedback` | `CreateFeedBackRequest` | `String` |
| `GET` | `feedback/list?p=&l=` | – | `PageResponse<FeedBack>` |
| `GET` | `feedback/{id}` | – | `FeedBackConversation` |
| `POST` | `feedback/msg` | `FeedBackReplyRequest` | `FeedBackReply` |
| `GET` | `fqa/list?p=&l=` | – | `PageResponse<Faq>` |
| `GET` | `bike/exception?code=&modelId=` | – | `BikeErrorCode` (human text for `E`+code) |
| `GET` | `bike/list?p=&l=` | – | `PageResponse<BikeException>` |
| `POST` | `bike/exception` | `UploadBikeErrorRequest` | `String` |
| `DELETE` | `bike/exception/del/{id}` | – | `String` |
| `POST` | `oss/batch-upload` | streaming `RequestBody` | `List<UploadResult>` (avatar/photo upload) |

### 3.4 Important DTOs

```
User          { id, email, phone, name, nickName, headImg, backImg, birthday, city, country,
                gender, height, weight, isVip, status, registerTime, lastActiveTime, medal{...} }
CarDevice     { id, userId, carName, bluetooth (MAC), bleUUID{...}, uuidJson, uuidType,
                modelId, modelCode, modelName, modelType, brandId, brandName, hardSn,
                hardVersion, softVersion, img, imgs, topImg, qrcode, battery, lock, level,
                voltage, motor, wheelSize, width, maxSpeed, minSpeed, rateLimit, unitType,
                ownership, status, isIot, isNavi, isSpeedLimit, isUpdate, registerTime, selectTime }
RealTimeTripData { bikeId, userId, sumMileage, sumTime, sumCalorie, maxSpeed, avgSeep, sumCarbonEmission }
HistoryRecord    { bikeId, userId, ridingTime, maxSpeed, timePeriod, mileage, ridingDate }
ModelConf        { code (ConfFunction value), name, gearList[{computerGear,viewGear,def}],
                   lightList[{…}], modelId, updateTimeMillis }
```

`CarDevice.bluetooth` is the BLE MAC the app hands to `BleConfig`; `CarDevice.uuidJson` is the
optional JSON carrying the four custom GATT UUIDs (doc 01, §1).

## 4. Practical flows (curl)

### 4.1 Email/password login and account dump

```bash
BASE=https://app.phantomgogo.com

curl -s -X POST $BASE/user/login \
     -H 'Content-Type: application/json' \
     -d '{"email":"you@example.com","password":"secret","type":1,"version":0}'
# → {"code":200,"message":"ok","data":{"token":"eyJhbGciOi..."}}

TOKEN=…    # from above

curl -s $BASE/user?version=1           -H "Authorization: Bearer $TOKEN"
curl -s $BASE/bike/user/list           -H "Authorization: Bearer $TOKEN"
curl -s $BASE/bike/real/time/<bikeId>  -H "Authorization: Bearer $TOKEN"
curl -s "$BASE/bike/track/not?date=2026-11-01&p=1&l=20" -H "Authorization: Bearer $TOKEN"
```

### 4.2 Phone + SMS login

```bash
# 1) captcha (base64 JPEG + uuid)
curl -s $BASE/captchaImage
# → {"code":200,"message":"","data":{"img":"/9j/4AAQSkZJRgABAgAAAQABAAD…","uuid":"bda3ba3a70cb4a1b9d6f6aa15d7ff82a"}}
#   note: no "data:" prefix — base64-decode and you get a JPEG


# 2) request the SMS code (code = captcha text, uuid from step 1)
curl -s -X POST $BASE/user/sms/send -H 'Content-Type: application/json' \
     -d '{"phone":"+15551234567","code":"ab12","uuid":"9f1c…","type":"2","version":0}'

# 3) log in with the received code
curl -s -X POST $BASE/user/login -H 'Content-Type: application/json' \
     -d '{"phone":"+15551234567","code":"123456","type":1,"version":0}'
```

### 4.3 Create an account

```bash
# email + password (RegisterAct → RegisterSuccessAct shows a "check your mail" screen)
curl -s -X POST $BASE/user/send-register-email -H 'Content-Type: application/json' \
     -d '{"email":"new@example.com","password":"S3cret!","version":0}'

# phone + SMS code (code from user/sms/send)
curl -s -X POST $BASE/user/mobile/register -H 'Content-Type: application/json' \
     -d '{"phone":"+15551234567","password":"S3cret!","code":"123456","version":0}'
```

### 4.4 Password reset / change

```bash
# email reset mail
curl -s "$BASE/user/send-forget-password-email/new@example.com"

# phone reset (code from user/sms/send)
curl -s -X PUT $BASE/user/password/mobile -H 'Content-Type: application/json' \
     -d '{"phone":"+15551234567","code":"123456","password":"NewS3cret!","version":0}'

# change while logged in
curl -s -X PUT $BASE/user/password/old -H "Authorization: Bearer $TOKEN" \
     -H 'Content-Type: application/json' \
     -d '{"oldPassword":"S3cret!","password":"NewS3cret!","version":0}'
```

## 5. Notes and caveats

* **No captcha bypass is documented here.** `captchaImage` + `user/sms/send` is the official path;
  automating it means solving the captcha image yourself.
* Account deletion uses `POST user/logout` with `{email,name,phone}` — the same path also performs a
  normal logout, so be careful.
* Errors always use the `{code, message}` envelope; `message` is localized server-side and is exactly
  what the app displays.
* The app trusts any TLS certificate (no pinning), so mitmproxy/Charles will show live traffic if you
  want to confirm shapes against a real account.
* The cloud copy of scooter data comes from the app itself: `POST bike/real/time` (aggregates) and
  `POST bike/track/not` (trips read over BLE, doc 01 §4.2). If you only use BLE you never need the
  backend; if you only use the backend you get whatever the phone last uploaded.

## 6. Live verification (recorded 2026-11-27)

Calls made directly against production, no account needed for the first two:

| Request | HTTP | Body | Meaning |
|---|---|---|---|
| `GET /captchaImage` | 200 | `{"code":200,"message":"","data":{"img":"/9j/4AAQ…","uuid":"bda3ba3a70cb4a1b9d6f6aa15d7ff82a"}}` | endpoint alive; `img` is base64 JPEG |
| `GET /bike/user/list` (no token) | 200 | `{"code":3001,"message":""}` | **3001 = not authenticated / token invalid** |
| `POST /user/login` (bad credentials) | 200 | `{"code":50022,"message":""}` | **50022 = wrong credentials** |

Consequences for a client:

* The server always answers HTTP 200 with the `{code,message,data}` envelope — check `code`, not the
  HTTP status.
* `message` can be empty; the app maps known codes to its own localized strings. Handle at least
  `3001` (re-login) and `50022` (bad credentials) explicitly.
* `captchaImage` needs no auth, so a captcha can be fetched before login.



