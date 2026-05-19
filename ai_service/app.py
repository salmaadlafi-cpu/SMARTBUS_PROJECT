from fastapi import FastAPI, Query
from sklearn.linear_model import LinearRegression
import numpy as np

app = FastAPI(title="SmartBus AI ETA Service")

# Tiny training set for a demo model:
# [distance_meters, hour_of_day] -> eta_minutes
X = np.array(
    [
        [150, 8],
        [300, 9],
        [500, 12],
        [750, 17],
        [900, 18],
        [1200, 19],
        [650, 7],
        [1000, 14],
    ]
)
y = np.array([2, 4, 5, 9, 11, 14, 7, 10])

model = LinearRegression()
model.fit(X, y)


@app.get("/health")
def health():
    return {"status": "ok", "service": "smartbus-ai"}


@app.get("/predict")
def predict(
    distance: float = Query(750, ge=0),
    time_of_day: int = Query(12, ge=0, le=23),
):
    prediction = model.predict(np.array([[distance, time_of_day]]))[0]
    traffic_hours = 7 <= time_of_day <= 9 or 17 <= time_of_day <= 19
    eta = max(1, round(float(prediction)))
    reason = "traffic detected" if traffic_hours else "normal traffic"
    return {"eta_ai": eta, "reason": reason}
