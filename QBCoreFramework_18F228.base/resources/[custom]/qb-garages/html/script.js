window.addEventListener("message", function (event) {
    const data = event.data;
    if (data.action === "VehicleList") {
        const garageLabel = data.garageLabel;
        const vehicles = data.vehicles;
        populateVehicleList(garageLabel, vehicles);
        displayUI();
    }
});

document.getElementById("close-btn").onclick = () => closeGarageMenu();

document.addEventListener("keydown", function (event) {
    if (event.key === "Escape") {
        closeGarageMenu();
    }
});

function closeGarageMenu() {
    const container = document.querySelector(".container");
    container.style.display = "none";

    fetch("https://qb-garages/closeGarage", {
        method: "POST",
        headers: {
            "Content-Type": "application/json; charset=UTF-8",
        },
        body: JSON.stringify({}),
    })
        .then((response) => response.json())
        .then((data) => {
            if (data === "ok") {
                return;
            } else {
                console.error("Failed to close Garage UI");
            }
        });
}

function displayUI() {
    const container = document.querySelector(".container");
    container.style.display = "block";   // 화면 전체(배경) · 가운데 판은 CSS 가 맞춰요
}

function populateVehicleList(garageLabel, vehicles) {
    const vehicleContainerElem = document.querySelector(".vehicle-table");
    const fragment = document.createDocumentFragment();

    while (vehicleContainerElem.firstChild) {
        vehicleContainerElem.removeChild(vehicleContainerElem.firstChild);
    }

    const garageHeader = document.getElementById("garage-header");
    garageHeader.textContent = garageLabel;
    document.getElementById("garage-sub").textContent = `내 차 ${vehicles.length}대`;
    if (!vehicles.length) {
        const empty = document.createElement("div");
        empty.classList.add("empty");
        empty.textContent = "여기 넣어 둔 차가 없어요.";
        fragment.appendChild(empty);
    }

    vehicles.forEach((v) => {
        const vehicleItem = document.createElement("div");
        vehicleItem.classList.add("vehicle-item");

        // 차 사진 (차량 판매소와 같은 곳에서 · 없으면 '사진 없음')
        const pic = document.createElement("div");
        pic.classList.add("pic");
        const img = document.createElement("img");
        img.src = `https://docs.fivem.net/vehicles/${encodeURIComponent(String(v.vehicle || "").toLowerCase())}.webp`;
        img.onerror = () => { pic.innerHTML = '<span class="none">사진 없음</span>'; };
        pic.appendChild(img);
        vehicleItem.appendChild(pic);

        // Vehicle Info: Name, Plate & Mileage
        const vehicleInfo = document.createElement("div");
        vehicleInfo.classList.add("vehicle-info");

        const vehicleName = document.createElement("span");
        vehicleName.classList.add("vehicle-name");
        vehicleName.textContent = v.vehicleLabel;
        vehicleInfo.appendChild(vehicleName);

        const plate = document.createElement("span");
        plate.classList.add("plate");
        plate.textContent = v.plate;
        vehicleInfo.appendChild(plate);

        const mileage = document.createElement("span");
        mileage.classList.add("mileage");
        mileage.textContent = `주행 ${v.distance}마일`;
        vehicleInfo.appendChild(mileage);

        // 다른 공영 주차장에 넣어 둔 차 (여기서 꺼내도 돼요)
        if (v.storedAt) {
            const at = document.createElement("span");
            at.classList.add("stored-at");
            at.textContent = `보관: ${String(v.storedAt).replace(/^공영 주차장\s*\((.*)\)$/, "$1")}`;
            vehicleInfo.appendChild(at);
        }

        // 차량 가치 (차 값 + 튜닝) · 원격 주차 · 견인소 요금이 이 가치에 따라 올라요
        if (v.value) {
            const val = document.createElement("span");
            val.classList.add("stored-at");
            val.textContent = `차량 가치 ${Number(v.value).toLocaleString()}원` + (v.tuning > 0 ? ` (튜닝 ${Number(v.tuning).toLocaleString()}원 포함)` : "");
            vehicleInfo.appendChild(val);
        }

        vehicleItem.appendChild(vehicleInfo);

        // Finance Info
        const financeDriveContainer = document.createElement("div");
        financeDriveContainer.classList.add("finance-drive-container");
        const financeInfo = document.createElement("div");
        financeInfo.classList.add("finance-info");

        if (v.balance && v.balance > 0) {
            financeInfo.textContent = "남은 할부 " + Number(v.balance.toFixed(0)).toLocaleString() + "원";
        } else {
            financeInfo.textContent = "완납";
        }

        financeDriveContainer.appendChild(financeInfo);

        // Drive Button
        let status;
        let isDepotPrice = false;

        if (v.state === 0) {
            if (v.depotPrice && v.depotPrice > 0) {
                isDepotPrice = true;

                if (v.type === "public") {
                    status = "Depot";
                } else if (v.type === "depot") {
                    status = "$" + v.depotPrice.toFixed(0);
                } else {
                    status = "Out";
                }
            } else {
                status = "Out";
            }
        } else if (v.state === 1) {
            if (v.depotPrice && v.depotPrice > 0) {
                isDepotPrice = true;

                if (v.type === "depot") {
                    status = "$" + v.depotPrice.toFixed(0);
                } else if (v.type === "public") {
                    status = "Depot";
                } else {
                    status = "Drive";
                }
            } else {
                status = "Drive";
            }
        } else if (v.state === 2) {
            status = "Impound";
        }

        const driveButton = document.createElement("button");
        driveButton.classList.add("drive-btn");
        driveButton.textContent = ({ Depot: "견인소에 있음", Out: "꺼내 둠", Drive: "꺼내기", Impound: "경찰 압수" })[status] || status.replace(/^\$(\d+)$/, (_, n) => "꺼내기 " + Number(n).toLocaleString() + "원");

        if (status === "Depot" || status === "Impound") {
            driveButton.disabled = true;
        }

        if (status === "Out") {
            driveButton.classList.add("out");
            driveButton.textContent = "꺼내 둠 · 위치 보기";
        }

        driveButton.onclick = function () {
            if (driveButton.disabled) return;

            const vehicleStats = {
                fuel: v.fuel,
                engine: v.engine,
                body: v.body,
            };

            const vehicleData = {
                vehicle: v.vehicle,
                garage: v.garage,
                index: v.index,
                plate: v.plate,
                type: v.type,
                depotPrice: v.depotPrice,
                stats: vehicleStats,
            };

            if (status === "Out") {
                fetch("https://qb-garages/trackVehicle", {
                    method: "POST",
                    headers: {
                        "Content-Type": "application/json; charset=UTF-8",
                    },
                    body: JSON.stringify(v.plate),
                })
                    .then((response) => response.json())
                    .then((data) => {
                        if (data === "ok") {
                            closeGarageMenu();
                        } else {
                            return;
                        }
                    });
            } else if (isDepotPrice) {
                fetch("https://qb-garages/takeOutDepo", {
                    method: "POST",
                    headers: {
                        "Content-Type": "application/json; charset=UTF-8",
                    },
                    body: JSON.stringify(vehicleData),
                })
                    .then((response) => response.json())
                    .then((data) => {
                        if (data === "ok") {
                            closeGarageMenu();
                        } else {
                            console.error("Failed to pay depot price.");
                        }
                    });
            } else {
                fetch("https://qb-garages/takeOutVehicle", {
                    method: "POST",
                    headers: {
                        "Content-Type": "application/json; charset=UTF-8",
                    },
                    body: JSON.stringify(vehicleData),
                })
                    .then((response) => response.json())
                    .then((data) => {
                        if (data === "ok") {
                            closeGarageMenu();
                        } else {
                            console.error("Failed to close Garage UI.");
                        }
                    });
            }
        };

        financeDriveContainer.appendChild(driveButton);

        // 원격 주차: 꺼내 둔 차를 지금 이 주차장으로 불러 넣기 (거리 비례 요금)
        if (status === "Out" && v.remoteFee) {
            const remote = document.createElement("button");
            remote.classList.add("drive-btn", "remote");
            const where = v.remoteKm != null ? `${v.remoteKm}km` : "위치 모름";
            remote.textContent = `원격 주차 · ${Number(v.remoteFee).toLocaleString()}원 (${where})`;
            remote.onclick = () => {
                if (remote.disabled) return;
                remote.disabled = true;
                fetch("https://qb-garages/remotePark", {
                    method: "POST",
                    headers: { "Content-Type": "application/json; charset=UTF-8" },
                    body: JSON.stringify({ plate: v.plate, index: v.index }),
                }).then(() => closeGarageMenu());
            };
            financeDriveContainer.appendChild(remote);
        }
        // 폐차: 엔진이나 차체가 0% 이하인 차 (공영 주차장에 있는 차만) · 두 번 눌러야 해요
        if (v.type === "public" && v.state === 1 && (v.engine <= 0 || v.body <= 0)) {
            const scrap = document.createElement("button");
            scrap.classList.add("drive-btn", "remote");
            scrap.textContent = "폐차";
            scrap.onclick = () => {
                if (scrap.disabled) return;
                if (!scrap.dataset.sure) { scrap.dataset.sure = "1"; scrap.textContent = "정말 폐차? (차가 영영 사라져요)"; return; }
                scrap.disabled = true;
                fetch("https://qb-garages/scrap", {
                    method: "POST",
                    headers: { "Content-Type": "application/json; charset=UTF-8" },
                    body: JSON.stringify({ plate: v.plate, index: v.index }),
                }).then(() => closeGarageMenu());
            };
            financeDriveContainer.appendChild(scrap);
        }
        vehicleItem.appendChild(financeDriveContainer);

        // Progress Bars: Fuel, Engine, Body
        const stats = document.createElement("div");
        stats.classList.add("stats");

        const maxValues = {
            fuel: 100,
            engine: 1000,
            body: 1000,
        };

        ["fuel", "engine", "body"].forEach((statLabel) => {
            const stat = document.createElement("div");
            stat.classList.add("stat");
            const label = document.createElement("div");
            label.classList.add("label");
            label.textContent = ({ fuel: '연료', engine: '엔진', body: '차체' })[statLabel] || statLabel;
            stat.appendChild(label);
            const progressBar = document.createElement("div");
            progressBar.classList.add("progress-bar");
            const progress = document.createElement("span");
            const progressText = document.createElement("span");
            progressText.classList.add("progress-text");
            const percentage = Math.max(0, (v[statLabel] / maxValues[statLabel]) * 100);   // 터진 차는 엔진이 -400% 처럼 나와서 0 으로
            progress.style.width = percentage + "%";
            progressText.textContent = Math.round(percentage) + "%";

            if (percentage >= 75) {
                progress.classList.add("bar-green");
                if (percentage > 45) {
                    progressText.style.color = "var(--md-on-success)";
                }
            } else if (percentage >= 50) {
                progress.classList.add("bar-yellow");
                if (percentage > 45) {
                    progressText.style.color = "var(--md-on-warning)";
                }
            } else {
                progress.classList.add("bar-red");
                // Keep default text color for low percentages
            }

            progressBar.appendChild(progressText);
            progressBar.appendChild(progress);
            stat.appendChild(progressBar);
            stats.appendChild(stat);
            vehicleItem.appendChild(stats);
        });

        fragment.appendChild(vehicleItem);
    });

    vehicleContainerElem.appendChild(fragment);
}
