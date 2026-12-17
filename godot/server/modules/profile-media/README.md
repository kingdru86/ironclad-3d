# profile-media (server module)

Optional. Profile pictures and cover images. Remove it from `modules/catalog.json` and the
server simply has no `/v1/media/` routes; profiles keep working and clients fall back to
the built-in portraits and headers.

| Route | Who | Notes |
| --- | --- | --- |
| `POST /v1/media/profile` `{kind, data}` | the account owner | `kind` is `avatar` (256x256 PNG) or `cover` (1200x400 JPEG); `data` is base64 of a PNG or JPEG up to 512 KB (avatar) or 700 KB (cover) |
| `GET /v1/media/profile?username=X&kind=K` | anyone the profile's privacy allows | returns base64 `data`; 403 when the profile is hidden, 404 when nothing is set |
| `POST /v1/media/remove` `{kind}` | the account owner | |

The upload is decoded, cropped to the target shape, resized and encoded again, so it is
always a valid image of bounded size and carries none of the original's metadata. Sources
over 4096 pixels or under 32 pixels are refused before decoding. Twelve uploads an hour per account.
