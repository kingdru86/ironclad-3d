# Economy: Recovery shelf (`economy-recovery` 0.1.0)

Items still in a death bag when its 45 minutes run out are not lost. They go onto the city's
recovery shelf:

1. **Buy back:** for 24 hours only the character who lost an item may buy it, for its value.
   The owner gets a notification.
2. **Market:** then anyone may buy it, for 1.5x its value, for 7 days.
3. **Sold off:** what nobody buys is sold to traders; a quarter of its value goes to the treasury.

Every gold piece paid goes to the city treasury. Value: gear is `(8 + 2 x item level) x` its
rarity (1, 1.5, 2.5, 4, 6 from Common to Mythic); other items use their `sell` price. All times,
rates and the shelf size (500) are settings.

It hears about lost items from the `items.remains_expired` event, published by the death bag, so
neither module calls the other; without the death bag the shelf simply stays empty. Players use
it in game from **MENU > CITY**. Saved as `shelf`. Tests: `tests/economy_test.gd`.
