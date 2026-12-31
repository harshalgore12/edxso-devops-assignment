import re, time, urllib.request
from urllib.parse import urljoin
from prometheus_client import Gauge, start_http_server

OK = Gauge("frontend_check_success", "1 if the API URL used by the web page works")
start_http_server(9100)
while True:
    try:
        js = urllib.request.urlopen("http://api:8000/config.js", timeout=5).read().decode()
        base = re.search(r'API_BASE="([^"]*)"', js).group(1)
        urllib.request.urlopen(urljoin("http://api:8000/", base + "/health"), timeout=5)
        OK.set(1)
    except Exception as exc:
        print("frontend check failed:", exc, flush=True)
        OK.set(0)
    time.sleep(15)
