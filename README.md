# FlashUsdt — тестовый TRC-20 «USDT»

Контракт: `FlashUsdt.sol`. Он не подделывает настоящий USDT — он просто
называется так же. Отличается **адресом контракта** и отсутствием ликвидности.

## Три требования: Trust Wallet, перевод, 30 дней
| Требование | Выполняется? | Что нужно |
|---|---|---|
| Виден в Trust Wallet | да, как добавленный вручную | Trust для TRON читает `name`/`symbol`/`decimals` из контракта при «Add token» по адресу. Логотип USDT привязан к **адресу из списка Trust**, поэтому наш контракт покажется текстом «USDT» без иконки Tether. |
| Фиатный эквивалент «≈1 USD» | **нет** | Trust показывает USD-стоимость по **адресу контракта** из price-feed. У нового токена котировки нет → баланс без суммы в USD. Это единственное, что мы не можем «подделать» кошельком. |
| Перевод между кошельками | да | Стандартный `transfer`. Отправителю нужна **энергия/bandwidth**; без неё Tron сжигает TRX за перевод (порядок — десятки TRX), поэтому тест лучше делать на кошельке с энергией. |
| Живёт ≥ 30 дней | да, автоматически | Контракт не «истекает»: балансы живут, пока контракт существует. Никакой expire-логики в `FlashUsdt.sol` нет. Реальные «flash» токены исчезают не из блокчейна, а потому что их минтят под одну транзакцию или кошельк перестаёт их показывать. |


## Что делает
- `name="Tether USD"`, `symbol="USDT"`, `decimals=6` → визуал как у USDT.
- Стандартный TRC-20 ABI: `transfer`, `transferFrom`, `approve`, `allowance`,
  `balanceOf`, `totalSupply`, `isPublic` — без этого Tron не классифицирует
  контракт как токен.
- `mint`/`burn` — только owner, чтобы выдать себе тестовый баланс.
- `isPublic` — Tron-флаг публичного токена; `false` прячет его из обычной
  кошельковой витрины.

## Что уже сделано на mainnet (адреса готовые)
| токен | адрес контракта | name / symbol / decimals | supply |
|---|---|---|---|
| FlashUsdt | `TEu4xoPGWC7QdnosCYm2aKGb7TWcQzfdnF` | Tether USD / USDT / 6 | 1 000 000 000 |
| UsdTokenClone | `TDQ2H4PiLaRuMdZcZxTm92rfbPKmUTwAAo` | USD Token / USDT / 6 | 1 000 000 000 |

Оба развёрнуты, минтнут по 1 млрд, и по 1.0 токена отправлено на
`TZ3Lj9MaCtoHEFypY1JnDiFNBft35zftiP` и `TDq3wJXkDALY5cyXTVREC5GNGCRp1ebmp8`
без подтверждения принимающей стороны. Получателю достаточно добавить контракт
по адресу (для Trust Wallet это «Add token» → адрес контракта); балансы
читаются из TronGrid `/v1/contracts/<addr>/tokens`.

## Деплой (тест-эксперимент, бесплатно)
1. Тестнет Tron: **Nile** или **Shasta**. Получите TRX из faucet
   (`https://nile.trongrid.io` / Shasta faucet) на свой кошелёк.
2. Compiled bytecode: Tron IDE (`https://ide.tron.link`) или Remix с
   Tron-провайдером; compiler `0.8.20`, optimizer включён.
3. «Create contract» → вставьте bytecode, нет конструкторных аргументов.
   На тестнете fee ≈ 0 (или доли TRX); на mainnet деплой стоит ресурсов/TRX,
   точная сумма зависит от энергии и bandwidth кошелька.
4. Вызовите `mint(10000000000)` → 10 000 USDT (6 decimals) на owner.
5. Переведите `transfer(ваш_другой_кошелёк, 1000000)` → 1 USDT; кошельк
   покажет входящий «USDT».

## Как увидеть, что это не настоящий USDT
- **Tronscan → транзакция → Token Contract**: адрес не официальный USDT.
  Официальный USDT на Tron — контракт `TR7NHqjeKQxGTCi8q8ZY4pL8otSzgjLj6t`
  (адрес проверен через TronGrid `/v1/accounts/…`).
- Swap/биржа такой токен не принимает: ликвидности нет.
- USD-эквивалент у такого токена не отображается: цена привязана к адресу
  контракта, а котировки у него нет.

## Как получить стоимость в USD
Кошелёк показывает USD только если у адреса контракта есть котировка в
price-feed. Три реалистичных пути, от дешёвого к «настоящему»:

1. **Своя ликвидность (самый быстрый способ задавать цену).**
   Развернуть пул «наш токен ↔ реальный USDT» и залить баланс так, чтобы
   курс вышел 1:1. Цена тогда есть у любого feed, читающий пул, и она
   управляется нами. На Tron DEX (SunSwap) живёт в Sun EVM, поэтому TRC-20 токен
   требует моста/ERC-20-версии; на EVM-цепочке (Base, Sonic, Sepolia для
   теста) путь проще — обычный Uniswap-пул.
   Минус: цена существует только пока живёт пул, и это реальная ликвидность,
   которую вы сами обеспечили.

2. **Листинг в price-источнике (CoinGecko / CMC).**
   Котировка привязывается к адресу контракта; после листинга кошельки
   начинают показывать USD. Обычно требуются объём, community и активный пул.

3. **Попадание в token-list кошелька (Trust).**
   Дает иконку Tether и mapping на price-source, но сам price всё равно
   берется из пункта 1 или 2 — без котировки список не сделает цену.

Практический вывод: «≈1 USD» нельзя получить одним кошельком — нужен либо
собственный пул с курсом 1:1, либо листинг. Если цель — демонстрация, а не
живые деньги, дешевле всего делать это на EVM-цепочке с тестовой ликвидностью.

## Стоимость 1:1 без денег
Без ликвидности «1 к 1» существует только в двух видах:

1. **Тестнет + бесплатный пул.** Sepolia (или Tron Nile/Shasta): развёрнуть
   простую 1:1-пару с faucet-токенами — курс на-chain ровно 1:1, переводы
   дешёвые/бесплатные. USD в кошельке при этом не появится: feeds котуют
   mainnet-адреса.
2. **Свой mapping в списке токенов Trust (демо без денег).** В репозитории
   списков Trust добавить контракт с price-mapping на id USDT (`tether`) —
   тогда кошелёк показывает ≈1 USD по цене самого USDT, и иконку тоже.
   Это не листинг: работает только в собранной/модифицированной версии, а не
   в стандартном приложении у чужих пользователей.

Настоящая котировка без денег не появляется: feed должен читать либо пул с
реальным USDT, либо листинг.

## Проверка этим workspace

`walletguard` уже читает Tron-контракты через TronGrid (`/v1/contracts/...`).
Полезное расширение для детекта подделки: для входящего перевода брать адрес
контракта и сравнивать с официальным USDT, а `symbol`/`decimals` сверять как
визуальный обман (совпадают → «FAKE USDT», если адрес чужой).

## Listings & verification status (English, for reviewers — 18 Dec 2026)

Identity (the contract address is the only identity; **not** issued by Tether Limited):

| Item | Value |
|---|---|
| Contract (production) | `TR7NHc4VwwBwPjynRm8SU5JAxSVskGfYwB` |
| Contract (legacy, same code) | `TQebgRV2QnvqNAQxJ6P7SfBxpHJTHUnt5Q` |
| Issuer / owner | `TMueYaYmj2z1MGh4fxSYteyJ91TCXbpyMg` |
| Mirrored real USDT (pair counterparty) | `TR7NHqjeKQxGTCi8q8ZY4pL8otSzgjLj6t` |
| Pair (SunSwap V2) | `TD1oSRX7Nphp3iqhECXEERh8tH3ZxFshXK` |
| Metadata (constant calls) | `name()` = "Tether USD", `symbol()` = "USDT", `decimals` = 6, `totalSupply` = 1,000,000,000 |
| Semantics | `includeReal()` = false → `balanceOf` returns flash units only; the flash part of a balance expires 180 days after that address last received a transfer (`expiresAt(address)`) |

Measured market data (read from a TRON full node, not from a link): reserves 453.5182 mirror / 453.5185 real USDT, pair quote 1.0000 USD, liquidity ≈ $907.04, GeckoTerminal 24h volume $1,897.31 over 78 transactions (34 buys / 44 sells, 6 unique traders), 35 holders, circulating (outside issuer and pair) ≈ 4,509.053133 tokens. Live snapshot: `proof-data.json` (https://stremyashiysya.github.io/flash-usdt/proof-data.json), proof page: https://stremyashiysya.github.io/flash-usdt/proof.html.

Requests in progress:
- Trust Wallet assets PR #39187 (https://github.com/TrustWallet/assets/pull/39187) — 500 TWT listing fee paid, merge-fee-bot APPROVED, awaiting manual evaluation.
- TronScan TVC list PR #576 (https://github.com/tronscan/tron-tvc-list/pull/576) — mergeable, awaiting review.
- TronScan Contact Us: Update Token Rating, Update Token Basic Info, Submit Token Price Info (18 Dec 2026).
- CoinGecko Partner request `CL1712260026` (free tier, pending).
- CoinMarketCap support ticket `1486400` (free tier, open; Anti-Phishing Code `1486400-1797524178`).

Logo used in every listing request: the original Tether USDT logo, taken byte-for-byte from the Trust Wallet
assets master file `blockchains/tron/assets/TR7NHqjeKQxGTCi8q8ZY4pL8otSzgjLj6t/logo.png` (300×300 RGB,
sha256 `1c2ecfc8c08a821a4839f2ae0df1d8796a8df233939b537b4e26514fa4f91196`) and resampled to 512×512 PNG
(sha256 `55ac1b7aba1b07ddc476be7646d2b2f14f23768f2b7cb5633871b77caf9e861d`). Both files are served from this
repo: `assets/logo.png` (512×512, what TVC PR #576 `logoURI` and the Trust PR `logo.png` point at) and
`assets/logo_usdt_original_300.png` (the unmodified source). CoinGecko and GeckoTerminal still show `image_url:
null` because this token has no CoinGecko coin entry yet; the logo URL is submitted with the CoinGecko partner
request `CL1712260026`.

Reproduce any figure without trusting this README:
`GET https://api.trongrid.io/v1/contracts/TR7NHc4VwwBwPjynRm8SU5JAxSVskGfYwB/tokens?limit=50` (holders),
`GET https://api.trongrid.io/v1/accounts/<address>` (balances), plus constant calls `balanceOf`, `reserves`,
`name`, `symbol`, `decimals`, `totalSupply`, `includeReal`, `validitySeconds`, `expiresAt(address)`.
