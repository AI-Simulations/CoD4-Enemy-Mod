"""Uploads video/all_ghillied_up_enemy.mp4 with youtube-explainer's saved channel authorization. Writes video/upload.json; never uploads twice."""
import json, os, sys
YT = r"D:\python\youtube-explainer"; sys.path.insert(0, YT); os.chdir(YT)
import pipeline
from googleapiclient.http import MediaFileUpload
HERE = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "video")
receipt = os.path.join(HERE, "upload.json")
if os.path.exists(receipt): sys.exit("already uploaded or started: " + open(receipt).read())
body = {"snippet": {"title": "All Ghillied Up, but you are the enemy | CoD4 played from the other side",
    "description": "Call of Duty 4's Ghillied Up, played as Zakhaev's guards. Price and MacMillan are the AI; every enemy soldier in the mission is you. "
        "When your soldier dies you take over the next one, until both snipers are down.\n\n"
        "Made with a mod for Call of Duty 4: Modern Warfare (single player) that swaps the mission scripts. Takes on Veteran and Hardened.\n"
        "Gameplay played by a scripted bot through the mod; captions added in editing. Game audio only.\n\n"
        "Download the mod and its source: https://github.com/AI-Simulations/CoD4-Enemy-Mod",
    "tags": ["Call of Duty 4", "CoD4", "All Ghillied Up", "Modern Warfare", "mod", "play as the enemy", "Pripyat", "Price", "MacMillan"],
    "categoryId": "20", "defaultLanguage": "en", "defaultAudioLanguage": "en"},
    "status": {"privacyStatus": "public", "selfDeclaredMadeForKids": False}}
api = pipeline.youtube()
actual = pipeline.channel_id(api, "@Moyano__")
json.dump({"state": "upload_started", "channel_id": actual}, open(receipt, "w"))
request = api.videos().insert(part="snippet,status", body=body, notifySubscribers=True,
    media_body=MediaFileUpload(os.path.join(HERE, "all_ghillied_up_enemy.mp4"), mimetype="video/mp4", chunksize=16 * 1024 * 1024, resumable=True))
response = None
while response is None:
    status, response = request.next_chunk(num_retries=3)
    if status: print("upload %.0f%%" % (status.progress() * 100), flush=True)
state = {"state": "uploaded", "channel_id": actual, "video_id": response["id"], "url": "https://youtu.be/" + response["id"], "privacy": response.get("status", {}).get("privacyStatus")}
try:
    api.thumbnails().set(videoId=response["id"], media_body=MediaFileUpload(os.path.join(HERE, "thumbnail.jpg"), mimetype="image/jpeg")).execute(); state["thumbnail"] = "set"
except Exception as e: state["thumbnail"] = str(e)[:300]
json.dump(state, open(receipt, "w"), indent=1); print(json.dumps(state))
