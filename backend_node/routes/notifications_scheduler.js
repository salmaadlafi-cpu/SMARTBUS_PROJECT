function startScheduler(sendToUser, tokenStore, getBuses) {
  const sentToday = new Set();

  setInterval(() => {
    const now = new Date();
    const today = now.toISOString().slice(0, 10);
    const buses = getBuses();

    buses
      .filter((bus) => bus.status === 'delayed')
      .forEach((bus) => {
        tokenStore.forEach((_token, userId) => {
          sendToUser(userId, {
            title: 'Retard détecté',
            body: `Bus ${bus.line} : retard en cours.`,
            data: { type: 'bus_delay', busId: String(bus.id) },
          }).catch(() => {});
        });
      });

    if (now.getHours() === 7 && !sentToday.has(today)) {
      tokenStore.forEach((_token, userId) => {
        sendToUser(userId, {
          title: 'Bonjour — votre trajet du jour',
          body: 'Consultez vos lignes favorites avant de partir.',
          data: { type: 'daily_summary' },
        }).catch(() => {});
      });
      sentToday.clear();
      sentToday.add(today);
    }
  }, 60000);
}

module.exports = { startScheduler };
