module bluemove_dex::stable_swap{

    use sui::object::{ID, UID};
    use std::string;
    use sui::balance::{Balance, Supply};
    use bluemove_dex::uq64x64;
    use bluemove_dex::math;
    use sui::coin::Coin;
    use sui::dynamic_object_field;
    use bluemove_dex::utils::{get_lp_name, get_token_name, sort_token_type, destroy_zero_coin};
    use sui::balance;
    use sui::coin;
    use sui::tx_context::TxContext;
    use bluemove_dex::stable_curve;
    use sui::event;
    use sui::tx_context;
    use sui::object;
    use sui::transfer;
    use sui::clock::Clock;
    use sui::clock;
    friend bluemove_dex::stable_router;

    const FEE_TO:address = @0x85bf745a737a34bf73f360c22d5c8aea1f1767f3c458f5269a7c2f821b9d3781;
    const DEV:address = @0x049cc391ab4d3503e03dbb24c4f9e28f3cdd2ddf8a459e0d43012c3868ffefa1;

    // List of errors
    const ERROR_ONLY_ADMIN: u64 = 0;
    const ERROR_ALREADY_INITIALIZED: u64 = 1;
    const ERROR_NOT_CREATOR: u64 = 2;
    const ERROR_INSUFFICIENT_LIQUIDITY_MINTED: u64 = 4;
    const ERROR_INSUFFICIENT_AMOUNT: u64 = 6;
    const ERROR_INSUFFICIENT_LIQUIDITY: u64 = 7;
    const ERROR_INVALID_AMOUNT: u64 = 8;
    const ERROR_TOKENS_NOT_SORTED: u64 = 9;
    const ERROR_INSUFFICIENT_LIQUIDITY_BURNED: u64 = 10;
    const ERROR_INSUFFICIENT_OUTPUT_AMOUNT: u64 = 13;
    const ERROR_INSUFFICIENT_INPUT_AMOUNT: u64 = 14;
    const ERROR_K: u64 = 15;
    const ERROR_NOT_ADMIN: u64 = 17;
    const ERROR_NOT_FEE_TO: u64 = 18;
    const ERROR_NOT_EQUAL_EXACT_AMOUNT: u64 = 19;
    const ERROR_NO_FEE_WITHDRAW: u64 = 21;
    const ERROR_SAME_COIN: u64 = 22;
    const ERROR_POOL_NOT_EXIST: u64 = 23;
    const ERROR_POOL_IS_FREE:u64 = 24;
    /// For when supplied Coin is zero.
    const EZeroAmount: u64 = 0;

    /// For when pool fee is set incorrectly.
    /// Allowed values are: [0-10000).
    const EWrongFee: u64 = 1;

    /// For when someone tries to swap in an empty pool.
    const EReservesEmpty: u64 = 2;

    /// For when initial LSP amount is zero.
    const EShareEmpty: u64 = 3;

    /// For when someone attempts to add more liquidity than u128 Math allows.
    const EPoolFull: u64 = 4;

    /// The integer scaling setting for fees calculation.
    const FEE_SCALING: u128 = 10000;

    /// The max value that can be held in one of the Balances of
    /// a Pool. U64 MAX / FEE_SCALING
    const MAX_POOL_VALUE: u64 = {
        18446744073709551615 / 10000
    };

    /// Wrong amount used.
    const ERR_WRONG_AMOUNT: u64 = 200;
    /// Wrong reserve used.
    const ERR_WRONG_RESERVE: u64 = 201;
    /// Wrong order of coin parameters.
    const ERR_WRONG_COIN_ORDER: u64 = 208;
    /// Insufficient amount in Y reserves.
    const ERR_INSUFFICIENT_Y_AMOUNT: u64 = 202;
    /// Insufficient amount in X reserves.
    const ERR_INSUFFICIENT_X_AMOUNT: u64 = 203;
    /// Overlimit of X coins to swap.
    const ERR_OVERLIMIT_X: u64 = 204;
    /// Amount out less than minimum.
    const ERR_COIN_OUT_NUM_LESS_THAN_EXPECTED_MINIMUM: u64 = 205;
    /// Needed amount in great than maximum.
    const ERR_COIN_VAL_MAX_LESS_THAN_NEEDED: u64 = 206;
    /// Provided coins amount cannot be converted without the overflow at the current price
    const ERR_COIN_CONVERSION_OVERFLOW: u64 = 208;

    /// Max `u128` value.
    const MAX_U128: u128 = 340282366920938463463374607431768211455;

    // Error codes.

    /// When coins used to create pair have wrong ordering.
    const ERR_WRONG_PAIR_ORDERING: u64 = 100;

    /// When pair already exists on account.
    const ERR_POOL_EXISTS_FOR_PAIR: u64 = 101;

    /// When not enough liquidity minted.
    const ERR_NOT_ENOUGH_INITIAL_LIQUIDITY: u64 = 102;

    /// When not enough liquidity minted.
    const ERR_NOT_ENOUGH_LIQUIDITY: u64 = 103;

    /// When both X and Y provided for swap are equal zero.
    const ERR_EMPTY_COIN_IN: u64 = 104;

    /// When incorrect INs/OUTs arguments passed during swap and math doesn't work.
    const ERR_INCORRECT_SWAP: u64 = 105;

    /// Incorrect lp coin burn values
    const ERR_INCORRECT_BURN_VALUES: u64 = 106;

    /// When pool doesn't exists for pair.
    const ERR_POOL_DOES_NOT_EXIST: u64 = 107;

    /// Should never occur.
    const ERR_UNREACHABLE: u64 = 108;

    /// When `initialize()` transaction is signed with any account other than @liquidswap.
    const ERR_NOT_ENOUGH_PERMISSIONS_TO_INITIALIZE: u64 = 109;

    /// When both X and Y provided for flashloan are equal zero.
    const ERR_EMPTY_COIN_LOAN: u64 = 110;

    /// When pool is locked.
    const ERR_POOL_IS_LOCKED: u64 = 111;

    /// When user is not admin
    const ERR_NOT_ADMIN: u64 = 112;

    // Constants.

    /// Minimal liquidity.
    const MINIMAL_LIQUIDITY: u64 = 1000;

    /// Denominator to handle decimal points for fees.
    const FEE_SCALE: u64 = 10000;

    /// Denominator to handle decimal points for dao fee.
    const DAO_FEE_SCALE: u64 = 100;
    // Consts
    const MAX_U64: u128 = 18446744073709551615;

    struct LSP<phantom X, phantom Y> has drop {}


    struct Stable_Pool<phantom X, phantom Y> has key, store {
        id: UID,
        creator: address,
        token_x: Balance<X>,
        token_y: Balance<Y>,
        lsp_supply: Supply<LSP<X, Y>>,
        fee_x:Balance<X>,
        fee_y:Balance<Y>,
        last_price_x_cumulative: u128,
        last_price_y_cumulative: u128,
        // Scales are pow(10, token_decimals).
        x_scale: u64,
        y_scale: u64,
        is_freeze: bool,
        fee: u64,           // 1 - 100 (0.01% - 1%)
        dao_fee: u64,       // 0 - 100 (0% - 100%)
        last_block_timestamp:u64
    }


    struct Dex_Stable_Info has key, store {
        id: UID,
        fee_to: address,
        dev:address,
        total_pool_created: u64
    }

    struct Created_Stable_Pool_Event has copy, drop {
        pool_id: ID,
        creator: address,
        token_x_name: string::String,
        token_y_name: string::String,
        token_x_amount_in: u64,
        token_y_amount_in: u64,
        lsp_balance: u64
    }

    struct Add_Liquidity_Stable_Pool_Event has drop, copy {
        pool_id: ID,
        user: address,
        token_x_name: string::String,
        token_y_name: string::String,
        token_x_amount_in: u64,
        token_y_amount_in: u64,
        lsp_balance: u64
    }

    struct Remove_Liqidity_Stable_Pool_Event has drop, copy {
        pool_id: ID,
        user: address,
        token_x_name: string::String,
        token_y_name: string::String,
        token_x_amount_out: u64,
        token_y_amount_out: u64,
    }

    struct Stable_Swap_Event<phantom X, phantom Y> has drop, copy {
        pool_id: ID,
        user: address,
        token_x_in: string::String,
        amount_x_in: u64,
        token_y_in: string::String,
        amount_y_in: u64,
        token_x_out: string::String,
        amount_x_out: u64,
        token_y_out: string::String,
        amount_y_out: u64
    }

    struct Freeze_Stable_Pool_Event<phantom X, phantom Y> has drop, copy {
        pool_id: ID,
        token_x_name:string::String,
        amount_x:u64,
        token_y_name:string::String,
        amount_y:u64,
        lsp_balance: u64,
        is_freeze: bool
    }

    fun init(ctx: &mut TxContext) {
        // create share object
        transfer::public_share_object(Dex_Stable_Info {
            id: object::new(ctx),
            fee_to: FEE_TO,
            dev:DEV,
            total_pool_created: 0
        })
    }


    public entry fun set_fee_to(
        dex_info:&mut Dex_Stable_Info,
        fee_to:address,
        ctx:&mut TxContext){
        let sender_address = tx_context::sender(ctx);
        assert!(sender_address == dex_info.dev, ERROR_NOT_ADMIN);
        dex_info.fee_to = fee_to;
    }

    public entry fun set_dev_account(
        dex_info:&mut Dex_Stable_Info,
        new_dev:address,
        ctx:&mut TxContext
    ){
        let sender_address = tx_context::sender(ctx);
        assert!(sender_address == dex_info.dev, ERROR_NOT_ADMIN);
        dex_info.dev = new_dev;
    }

    public entry fun set_fee_config<X,Y>(
        fee:u64,
        dao_fee:u64,
        dex_info:&mut Dex_Stable_Info,
        ctx:&mut TxContext){
        let sender_address = tx_context::sender(ctx);
        assert!(sender_address == dex_info.dev, ERROR_NOT_ADMIN);
        if(sort_token_type<X,Y>()){
            let pool = get_stable_pool<X,Y>(dex_info);
            pool.fee = fee;
            pool.dao_fee = dao_fee;
        }else{
            let pool = get_stable_pool<Y,X>(dex_info);
            pool.fee = fee;
            pool.dao_fee = dao_fee;
        }
    }

    public entry fun withdraw_fee_stable_pool<X,Y>(
        dex_info:&mut Dex_Stable_Info,
        ctx:&mut TxContext
    ){
        let sender_address = tx_context::sender(ctx);
        assert!(sender_address == dex_info.fee_to || sender_address == dex_info.dev, ERROR_NOT_ADMIN);
        if (sort_token_type<X,Y>()){
            let pool = get_stable_pool<X,Y>(dex_info);
            withdraw_fee_stable_pool_internal<X,Y>(pool,ctx);
        }else {
            let pool = get_stable_pool<Y,X>(dex_info);
            withdraw_fee_stable_pool_internal<Y,X>(pool,ctx);
        }
    }

    fun withdraw_fee_stable_pool_internal<X,Y>(
        pool:&mut Stable_Pool<X,Y>,
        ctx:&mut TxContext
    ){
        let recipent = tx_context::sender(ctx);
        let fee_x_value = balance::value(&pool.fee_x);
        let fee_y_value = balance::value(&pool.fee_y);
        let balance_fee_x = balance::split(&mut pool.fee_x, fee_x_value);
        let balance_fee_y = balance::split(&mut pool.fee_y, fee_y_value);
        transfer::public_transfer(coin::from_balance(balance_fee_x,ctx),recipent);
        transfer::public_transfer(coin::from_balance(balance_fee_y,ctx),recipent);
    }


    public(friend) fun create_pool<X,Y>(
        x_decimal:u8,
        y_decimal:u8,
        fee:u64,
        dao_fee:u64,
        dex_info:&mut Dex_Stable_Info,
        clock:& Clock,
        ctx:&mut TxContext
    ){
        let sender_address = tx_context::sender(ctx);
        assert!(sender_address == dex_info.dev, ERR_NOT_ADMIN);
        if (sort_token_type<X, Y>()) {
            create_stable_pool_internal<X,Y>(x_decimal,y_decimal,fee,dao_fee,dex_info, clock,ctx);
        }else {
            create_stable_pool_internal<Y,X>(y_decimal,x_decimal,fee,dao_fee,dex_info, clock,ctx);
        };
    }



    fun create_stable_pool_internal<X,Y>(
        x_decimal:u8,
        y_decimal:u8,
        fee:u64,
        dao_fee:u64,
        dex_info:&mut Dex_Stable_Info,
        clock:&Clock,
        ctx:&mut TxContext
    ){

        let lp_name = get_lp_name<X, Y>();
        assert!(!dynamic_object_field::exists_(&dex_info.id, lp_name), ERROR_ALREADY_INITIALIZED);
        let sender_address = tx_context::sender(ctx);
        let lsp_supply = balance::create_supply(LSP<X, Y> {});
        let pool_uid = object::new(ctx);
        let pool_id = object::uid_to_inner(&pool_uid);

        // fee: u64,           // 1 - 100 (0.01% - 1%)
        // dao_fee: u64,       // 0 - 100 (0% - 100%)

        let time_stamp = clock::timestamp_ms(clock);

        let new_pool = Stable_Pool<X, Y> {
            id: pool_uid,
            creator: sender_address,
            token_x: balance::zero(),
            token_y: balance::zero(),
            fee_x:balance::zero(),
            fee_y:balance::zero(),
            last_price_x_cumulative:0,
            last_price_y_cumulative:0,
            x_scale:math::pow_10(x_decimal),
            y_scale:math::pow_10(y_decimal),
            fee,
            dao_fee,
            lsp_supply,
            is_freeze: false,
            last_block_timestamp:time_stamp
        };

        dex_info.total_pool_created = dex_info.total_pool_created + 1;
        dynamic_object_field::add(&mut dex_info.id, lp_name, new_pool);

        let token_x_name = get_token_name<X>();
        let token_y_name = get_token_name<Y>();

        event::emit(Created_Stable_Pool_Event{
            pool_id,
            creator:sender_address,
            token_x_name,
            token_y_name,
            token_x_amount_in:0,
            token_y_amount_in:0,
            lsp_balance:0
        })

    }


    public entry fun freeze_stable_pool<X,Y>(
        is_freeze:bool,
        dex_info:&mut Dex_Stable_Info,
        ctx:&mut TxContext
    ){
        let sender_address = tx_context::sender(ctx);
        assert!(sender_address == dex_info.dev, ERR_NOT_ADMIN);
        if (sort_token_type<X,Y>()){
            let pool = get_stable_pool<X,Y>(dex_info);
            freeze_stable_pool_internal<X,Y>(pool,is_freeze);
        }else{
            let pool = get_stable_pool<Y,X>(dex_info);
            freeze_stable_pool_internal<Y,X>(pool,is_freeze);
        }
    }

    fun freeze_stable_pool_internal<X,Y>(
        pool:&mut Stable_Pool<X,Y>,
        is_freeze:bool
    ){
        pool.is_freeze = is_freeze;
        let token_x_name = get_token_name<X>();
        let token_y_name = get_token_name<Y>();

        event::emit(Freeze_Stable_Pool_Event<X,Y>{
            pool_id:object::uid_to_inner(&pool.id),
            token_x_name,
            token_y_name,
            amount_x:balance::value(&pool.token_x),
            amount_y:balance::value(&pool.token_y),
            lsp_balance:balance::supply_value(&pool.lsp_supply),
            is_freeze:pool.is_freeze
        })
    }

    /// Add liquidity to pool `X`/`Y` with rationality checks.
    /// * `coin_x` - coin X to add as liquidity.
    /// * `min_coin_x_val` - minimum amount of coin X to add as liquidity.
    /// * `coin_y` - coin Y to add as liquidity.
    /// * `min_coin_y_val` - minimum amount of coin Y to add as liquidity.
    /// Returns remainders of coins X and Y, and LP coins: `(Coin<X>, Coin<Y>, Coin<LP<X, Y, Curve>>)`.
    ///
    /// Note: X, Y generic coin parameters must be sorted.
    public(friend) fun add_liquidity<X, Y>(
        pool:&mut Stable_Pool<X,Y>,
        clock:&Clock,
        coin_x: Coin<X>,
        min_coin_x_val: u64,
        coin_y: Coin<Y>,
        min_coin_y_val: u64,
        ctx:&mut TxContext
    ): (Coin<X>, Coin<Y>, Coin<LSP<X, Y>>) {
        assert!(!pool.is_freeze,ERR_POOL_IS_LOCKED);
        let sender_address = tx_context::sender(ctx);
        let coin_x_val = coin::value(&coin_x);
        let coin_y_val = coin::value(&coin_y);

        assert!(coin_x_val >= min_coin_x_val, ERR_INSUFFICIENT_X_AMOUNT);
        assert!(coin_y_val >= min_coin_y_val, ERR_INSUFFICIENT_Y_AMOUNT);

        let (optimal_x, optimal_y) =
            calc_optimal_coin_values<X, Y>(
                pool,
                coin_x_val,
                coin_y_val,
                min_coin_x_val,
                min_coin_y_val
            );

        let coin_x_opt = coin::split(&mut coin_x, optimal_x,ctx);
        let coin_y_opt = coin::split(&mut coin_y, optimal_y,ctx);

        let lp_coins = stable_mint<X, Y>(pool,clock,coin_x_opt, coin_y_opt,ctx);

        let token_x_name = get_token_name<X>();
        let token_y_name = get_token_name<Y>();

        event::emit(Add_Liquidity_Stable_Pool_Event{
            pool_id: object::uid_to_inner(&pool.id),
            user:sender_address,
            token_x_name,
            token_y_name,
            token_x_amount_in:optimal_x,
            token_y_amount_in:optimal_y,
            lsp_balance:coin::value(&lp_coins),

        });

        (coin_x, coin_y, lp_coins)
    }

    /// Burn liquidity coins `LP` and get coins `X` and `Y` back.
    /// * `lp_coins` - `LP` coins to burn.
    /// * `min_x_out_val` - minimum amount of `X` coins must be out.
    /// * `min_y_out_val` - minimum amount of `Y` coins must be out.
    /// Returns both `Coin<X>` and `Coin<Y>`: `(Coin<X>, Coin<Y>)`.
    ///
    /// Note: X, Y generic coin parameteres should be sorted.
    public(friend) fun remove_liquidity<X, Y>(
        pool:&mut Stable_Pool<X,Y>,
        clock:& Clock,
        lp_coins: Coin<LSP<X, Y>>,
        min_x_out_val: u64,
        min_y_out_val: u64,
        ctx:&mut TxContext
    ): (Coin<X>, Coin<Y>) {
        assert!(!pool.is_freeze,ERR_POOL_IS_LOCKED);
        let sender_address = tx_context::sender(ctx);
        let (x_out, y_out) = stable_burn<X, Y>(pool,clock,lp_coins,ctx);
        assert!(
            coin::value(&x_out) >= min_x_out_val,
            ERR_COIN_OUT_NUM_LESS_THAN_EXPECTED_MINIMUM
        );
        assert!(
            coin::value(&y_out) >= min_y_out_val,
            ERR_COIN_OUT_NUM_LESS_THAN_EXPECTED_MINIMUM
        );

        let token_x_name = get_token_name<X>();
        let token_y_name = get_token_name<Y>();

        event::emit(Remove_Liqidity_Stable_Pool_Event{
            pool_id:object::uid_to_inner(&pool.id),
            user:sender_address,
            token_x_name,
            token_y_name,
            token_x_amount_out:coin::value(&x_out),
            token_y_amount_out:coin::value(&y_out)
        });

        (x_out, y_out)
    }

    /// Swap exact amount of coin `X` for coin `Y`.
    /// * `coin_in` - coin X to swap.
    /// * `coin_out_min_val` - minimum amount of coin Y to get out.
    /// Returns `Coin<Y>`.
    public(friend) fun swap_exact_x_to_y<X, Y>(
        pool:&mut Stable_Pool<X,Y>,
        clock:&Clock,
        coin_in: Coin<X>,
        coin_out_min_val: u64,
        ctx:&mut TxContext
    ): Coin<Y> {
        assert!(!pool.is_freeze,ERR_POOL_IS_LOCKED);
        let coin_in_val = coin::value(&coin_in);
        let (r_x,r_y) = (balance::value(&pool.token_x),balance::value(&pool.token_y));
        let coin_out_val = get_amount_out<X, Y>(coin_in_val,r_x,r_y,pool.x_scale,pool.y_scale,pool.fee,FEE_SCALE);
        assert!(
            coin_out_val >= coin_out_min_val,
            ERR_COIN_OUT_NUM_LESS_THAN_EXPECTED_MINIMUM,
        );

        let coin_out = swap_coin_for_coin_unchecked<X, Y>(pool,clock,coin_in, coin_out_val,ctx);

        coin_out
    }

    public(friend) fun swap_exact_y_to_x<X,Y>(
        pool:&mut Stable_Pool<X,Y>,
        clock:&Clock,
        coin_in: Coin<Y>,
        coin_out_min_val: u64,
        ctx:&mut TxContext
    ):Coin<X>{
        assert!(!pool.is_freeze,ERR_POOL_IS_LOCKED);
        let coin_in_val = coin::value(&coin_in);
        let (r_x,r_y) = (balance::value(&pool.token_x),balance::value(&pool.token_y));
        let coin_out_val = get_amount_out<X, Y>(coin_in_val,r_y,r_x,pool.y_scale,pool.x_scale,pool.fee,FEE_SCALE);
        assert!(
            coin_out_val >= coin_out_min_val,
            ERR_COIN_OUT_NUM_LESS_THAN_EXPECTED_MINIMUM,
        );

        let coin_out = swap_coin_for_coin_unchecked_<X, Y>(pool,clock,coin_in, coin_out_val,ctx);
        coin_out
    }

    /// Swap max coin amount `X` for exact coin `Y`.
    /// * `coin_max_in` - maximum amount of coin X to swap to get `coin_out_val` of coins Y.
    /// * `coin_out_val` - exact amount of coin Y to get.
    /// Returns remainder of `coin_max_in` as `Coin<X>` and `Coin<Y>`: `(Coin<X>, Coin<Y>)`.
    public(friend) fun swap_x_to_exact_y<X, Y>(
        pool:&mut Stable_Pool<X,Y>,
        clock:&Clock,
        coin_max_in: Coin<X>,
        coin_out_val: u64,
        ctx:&mut TxContext
    ): (Coin<Y>, u64) {
        let sender = tx_context::sender(ctx);
        assert!(!pool.is_freeze,ERR_POOL_IS_LOCKED);
        let (r_x,r_y) = (balance::value(&pool.token_x),balance::value(&pool.token_y));
        let coin_in_val_needed = get_amount_in<X, Y>(coin_out_val,r_x,r_y,pool.fee,FEE_SCALE,pool.x_scale,pool.y_scale);
        let coin_val_max = coin::value(&coin_max_in);
        assert!(
            coin_in_val_needed <= coin_val_max,
            ERR_COIN_VAL_MAX_LESS_THAN_NEEDED
        );

        let coin_in = coin::split(&mut coin_max_in, coin_in_val_needed,ctx);
        let coin_in_val = coin::value(&coin_in);
        let coin_out = swap_coin_for_coin_unchecked<X, Y>(pool,clock,coin_in, coin_out_val,ctx);
        destroy_zero_coin(coin_max_in,sender);
        (coin_out,coin_in_val)
    }

    public(friend) fun swap_y_to_exact_x<X, Y>(
        pool:&mut Stable_Pool<X,Y>,
        clock:&Clock,
        coin_max_in: Coin<Y>,
        coin_out_val: u64,
        ctx:&mut TxContext
    ): (Coin<X>,u64) {

        let sender = tx_context::sender(ctx);

        assert!(!pool.is_freeze,ERR_POOL_IS_LOCKED);
        let (r_x,r_y) = (balance::value(&pool.token_x),balance::value(&pool.token_y));
        let coin_in_val_needed = get_amount_in<X, Y>(coin_out_val,r_y,r_x,pool.fee,FEE_SCALE,pool.y_scale,pool.x_scale);
        let coin_val_max = coin::value(&coin_max_in);
        assert!(
            coin_in_val_needed <= coin_val_max,
            ERR_COIN_VAL_MAX_LESS_THAN_NEEDED
        );

        let coin_in = coin::split(&mut coin_max_in, coin_in_val_needed,ctx);
        let coin_in_val = coin::value(&coin_in);
        let coin_out = swap_coin_for_coin_unchecked_<X, Y>(pool,clock,coin_in, coin_out_val,ctx);
        destroy_zero_coin(coin_max_in,sender);
        (coin_out,coin_in_val)
    }

    /// Swap coin `X` for coin `Y` WITHOUT CHECKING input and output amount.
    /// So use the following function only on your own risk.
    /// * `coin_in` - coin X to swap.
    /// * `coin_out_val` - amount of coin Y to get out.
    /// Returns `Coin<Y>`.
    public(friend) fun swap_coin_for_coin_unchecked<X, Y>(
        pool:&mut Stable_Pool<X,Y>,
        clock:&Clock,
        coin_in: Coin<X>,
        coin_out_val: u64,
        ctx:&mut TxContext
    ): Coin<Y> {
        let (zero, coin_out) = swap<X, Y>(pool,clock,coin_in, 0, coin::zero(ctx), coin_out_val,ctx);
        coin::destroy_zero(zero);
        coin_out
    }

    public(friend) fun swap_coin_for_coin_unchecked_<X, Y>(
        pool:&mut Stable_Pool<X,Y>,
        clock:&Clock,
        coin_in: Coin<Y>,
        coin_out_val: u64,
        ctx:&mut TxContext
    ): Coin<X> {
        let (coin_out,zero) = swap<X, Y>(pool, clock,coin::zero(ctx), coin_out_val, coin_in, 0,ctx);
        coin::destroy_zero(zero);
        coin_out
    }


    /// Mint new liquidity coins.
    /// * `coin_x` - coin X to add to liquidity reserves.
    /// * `coin_y` - coin Y to add to liquidity reserves.
    /// Returns LP coins: `Coin<LP<X, Y, Curve>>`.
    fun stable_mint<X, Y>(
        pool: &mut Stable_Pool<X, Y>,
        clock:& Clock,
        coin_x: Coin<X>,
        coin_y: Coin<Y>,
        ctx: &mut TxContext): Coin<LSP<X, Y>> {

        let total_supply = ((balance::supply_value(&pool.lsp_supply)) as u128);
        let x_reserve_size = balance::value(&pool.token_x);
        let y_reserve_size = balance::value(&pool.token_y);

        let x_provided_val = coin::value<X>(&coin_x);
        let y_provided_val = coin::value<Y>(&coin_y);

        let provided_liq = if (total_supply == 0) {
            let initial_liq = math::sqrt_u64(math::mul_to_u128(x_provided_val, y_provided_val));
            assert!(initial_liq > MINIMAL_LIQUIDITY, ERR_NOT_ENOUGH_INITIAL_LIQUIDITY);
            initial_liq - MINIMAL_LIQUIDITY
        } else {
            let x_liq = math::mul_div_u128((x_provided_val as u128), total_supply, (x_reserve_size as u128));
            let y_liq = math::mul_div_u128((y_provided_val as u128), total_supply, (y_reserve_size as u128));
            if (x_liq < y_liq) {
                x_liq
            } else {
                y_liq
            }
        };
        assert!(provided_liq > 0, ERR_NOT_ENOUGH_LIQUIDITY);

        let blance_x = coin::into_balance(coin_x);
        let blance_y = coin::into_balance(coin_y);

        balance::join(&mut pool.token_x, blance_x);
        balance::join(&mut pool.token_y, blance_y);

        let lp_coins = balance::increase_supply(&mut pool.lsp_supply,provided_liq);
        let lp = coin::from_balance(lp_coins, ctx);
        update_oracle<X, Y>(pool, clock, x_reserve_size, y_reserve_size);
        lp
    }

    /// Burn liquidity coins (LP) and get back X and Y coins from reserves.
    /// * `lp_coins` - LP coins to burn.
    /// Returns both X and Y coins - `(Coin<X>, Coin<Y>)`.
    fun stable_burn<X, Y>(
        pool: &mut Stable_Pool<X, Y>,
        clock:&Clock,
        lp_coins: Coin<LSP<X, Y>>,
        ctx:&mut TxContext): (Coin<X>, Coin<Y>) {

        let burned_lp_coins_val = coin::value(&lp_coins);
        let lp_coins_total = ((balance::supply_value(&pool.lsp_supply)) as u128);
        let x_reserve_val = balance::value(&pool.token_x);
        let y_reserve_val = balance::value(&pool.token_y);

        let lp_balance = coin::into_balance(lp_coins);

        // Compute x, y coin values for provided lp_coins value
        let x_to_return_val = math::mul_div_u128((burned_lp_coins_val as u128), (x_reserve_val as u128), lp_coins_total);
        let y_to_return_val = math::mul_div_u128((burned_lp_coins_val as u128), (y_reserve_val as u128), lp_coins_total);
        assert!(x_to_return_val > 0 && y_to_return_val > 0, ERR_INCORRECT_BURN_VALUES);

        // Withdraw those values from reserves
        let x_balance_to_return = balance::split(&mut pool.token_x,x_to_return_val);
        let x_coin_return = coin::from_balance(x_balance_to_return,ctx);

        let y_balance_to_return = balance::split(&mut pool.token_y,y_to_return_val);
        let y_coin_return = coin::from_balance(y_balance_to_return,ctx);

        update_oracle<X, Y>(pool, clock ,x_reserve_val, y_reserve_val);

        balance::decrease_supply(&mut pool.lsp_supply, lp_balance);

        (x_coin_return, y_coin_return)
    }

    /// Swap coins (can swap both x and y in the same time).
    /// In the most of situation only X or Y coin argument has value (similar with *_out, only one _out will be non-zero).
    /// Because an user usually exchanges only one coin, yet function allow to exchange both coin.
    /// * `x_in` - X coins to swap.
    /// * `x_out` - expected amount of X coins to get out.
    /// * `y_in` - Y coins to swap.
    /// * `y_out` - expected amount of Y coins to get out.
    /// Returns both exchanged X and Y coins: `(Coin<X>, Coin<Y>)`.
    fun swap<X, Y>(
        pool:&mut Stable_Pool<X,Y>,
        clock:&Clock,
        x_in: Coin<X>,
        x_out: u64,
        y_in: Coin<Y>,
        y_out: u64,
        ctx:&mut TxContext
    ): (Coin<X>, Coin<Y>){

        let x_in_val = coin::value(&x_in);
        let y_in_val = coin::value(&y_in);

        assert!(x_in_val > 0 || y_in_val > 0, ERR_EMPTY_COIN_IN);

        let x_reserve_size = balance::value(&pool.token_x);
        let y_reserve_size = balance::value(&pool.token_y);

        // Deposit new coins to liquidity pool.
        balance::join(&mut pool.token_x,coin::into_balance(x_in));
        balance::join(&mut pool.token_y, coin::into_balance(y_in));

        // Withdraw expected amount from reserves.
        let x_balance_swapped = balance::split(&mut pool.token_x,x_out);
        let x_swapped = coin::from_balance(x_balance_swapped,ctx);
        let y_balance_swapped = balance::split(&mut pool.token_y,y_out);
        let y_swapped = coin::from_balance(y_balance_swapped,ctx);
        // Confirm that lp_value for the pool hasn't been reduced.
        // For that, we compute lp_value with old reserves and lp_value with reserves after swap is done,
        // and make sure lp_value doesn't decrease
        let (x_res_new_after_fee, y_res_new_after_fee) =
            new_reserves_after_fees_scaled(
                balance::value(&pool.token_x),
                balance::value(&pool.token_y),
                x_in_val,
                y_in_val,
                pool.fee
            );
        assert_lp_value_is_increased(
            pool.x_scale,
            pool.y_scale,
            (x_reserve_size as u128),
            (y_reserve_size as u128),
            (x_res_new_after_fee),
            (y_res_new_after_fee),
        );

        split_fee_to_dao(pool, x_in_val, y_in_val);

        update_oracle<X, Y>(pool, clock, x_reserve_size, y_reserve_size);

        // Return swapped amount.
        (x_swapped, y_swapped)
    }

    // Private functions.

    /// Get reserves after fees.
    /// * `x_reserve` - reserve X.
    /// * `y_reserve` - reserve Y.
    /// * `x_in_val` - amount of X coins added to reserves.
    /// * `y_in_val` - amount of Y coins added to reserves.
    /// * `fee` - amount of fee.
    /// Returns both X and Y reserves after fees.
    fun new_reserves_after_fees_scaled(
        x_reserve: u64,
        y_reserve: u64,
        x_in_val: u64,
        y_in_val: u64,
        fee: u64,
    ): (u128, u128) {
        let x_res_new_after_fee = ((x_reserve - math::mul_div(x_in_val, fee, FEE_SCALE)) as u128);
        let y_res_new_after_fee = ((y_reserve - math::mul_div(y_in_val, fee, FEE_SCALE)) as u128);
        (x_res_new_after_fee, y_res_new_after_fee)
    }

    /// Depositing part of fees to DAO Storage.
    /// * `pool` - pool to extract coins.
    /// * `x_in_val` - how much X coins was deposited to pool.
    /// * `y_in_val` - how much Y coins was deposited to pool.
    fun split_fee_to_dao<X, Y>(
        pool: &mut Stable_Pool<X, Y>,
        x_in_val: u64,
        y_in_val: u64
    ) {
        let fee_multiplier = pool.fee;
        let dao_fee = pool.dao_fee;
        // Split dao_fee_multiplier% of fee multiplier of provided coins to the DAOStorage
        let dao_fee_multiplier = if (fee_multiplier * dao_fee % DAO_FEE_SCALE != 0) {
            (fee_multiplier * dao_fee / DAO_FEE_SCALE) + 1
        } else {
            fee_multiplier * dao_fee / DAO_FEE_SCALE
        };
        let dao_x_fee_val = math::mul_div(x_in_val, dao_fee_multiplier, FEE_SCALE);
        let dao_y_fee_val = math::mul_div(y_in_val, dao_fee_multiplier, FEE_SCALE);

        let dao_x_in = balance::split(&mut pool.token_x,dao_x_fee_val);
        let dao_y_in = balance::split(&mut pool.token_y,dao_y_fee_val);
        balance::join(&mut pool.fee_x,dao_x_in);
        balance::join(&mut pool.fee_y, dao_y_in);
    }

    /// Compute and verify LP value after and before swap, in nutshell, _k function.
    /// * `x_scale` - 10 pow by X coin decimals.
    /// * `y_scale` - 10 pow by Y coin decimals.
    /// * `x_res` - X reserves before swap.
    /// * `y_res` - Y reserves before swap.
    /// * `x_res_with_fees` - X reserves after swap.
    /// * `y_res_with_fees` - Y reserves after swap.
    /// Aborts if swap can't be done.
    fun assert_lp_value_is_increased(
        x_scale: u64,
        y_scale: u64,
        x_res: u128,
        y_res: u128,
        x_res_with_fees: u128,
        y_res_with_fees: u128,
    ) {
        let lp_value_before_swap = stable_curve::lp_value(x_res, x_scale, y_res, y_scale);
        let lp_value_after_swap_and_fee = stable_curve::lp_value(x_res_with_fees, x_scale, y_res_with_fees, y_scale);
        assert!(lp_value_after_swap_and_fee > lp_value_before_swap, ERR_INCORRECT_SWAP);
    }


    /// Update current cumulative prices.
    /// Important: If you want to use the following function take into account prices can be overflowed.
    /// So it's important to use same logic in your math/algo (as Move doesn't allow overflow). See math::overflow_add.
    /// * `pool` - Liquidity pool to update prices.
    /// * `x_reserve` - coin X reserves.
    /// * `y_reserve` - coin Y reserves.
    fun update_oracle<X, Y>(
        pool: &mut Stable_Pool<X, Y>,
        clock:&Clock,
        x_reserve: u64,
        y_reserve: u64
    ){
        let last_block_timestamp = pool.last_block_timestamp;

        let block_timestamp = clock::timestamp_ms(clock);

        let time_elapsed = ((block_timestamp - last_block_timestamp) as u128);
        // let time_elapsed = 1;

        if (time_elapsed > 0 && x_reserve != 0 && y_reserve != 0) {
            let last_price_x_cumulative = uq64x64::to_u128(uq64x64::fraction(y_reserve, x_reserve)) * time_elapsed;
            let last_price_y_cumulative = uq64x64::to_u128(uq64x64::fraction(x_reserve, y_reserve)) * time_elapsed;

            pool.last_price_x_cumulative = math::overflow_add(pool.last_price_x_cumulative, last_price_x_cumulative);
            pool.last_price_y_cumulative = math::overflow_add(pool.last_price_y_cumulative, last_price_y_cumulative);

        };

        pool.last_block_timestamp = block_timestamp;
    }

    /// Get current cumulative prices.
    /// Cumulative prices can be overflowed, so take it into account before work with the following function.
    /// It's important to use same logic in your math/algo (as Move doesn't allow overflow).
    /// Returns (X price, Y price, block_timestamp).
    public fun get_cumulative_prices<X, Y>(liquidity_pool:&mut Stable_Pool<X,Y>): (u128, u128) {
        let last_price_x_cumulative = *&liquidity_pool.last_price_x_cumulative;
        let last_price_y_cumulative = *&liquidity_pool.last_price_y_cumulative;
        // let last_block_timestamp = liquidity_pool.last_block_timestamp;

        (last_price_x_cumulative, last_price_y_cumulative)
    }

    /// Get decimals scales (10^X decimals, 10^Y decimals) for stable curve.
    /// For uncorrelated curve would return just zeros.
    public fun get_decimals_scales<X, Y>(pool:&mut Stable_Pool<X,Y>): (u64, u64) {
        (pool.x_scale, pool.y_scale)
    }

    /// Calculate optimal amounts of `X`, `Y` coins to add as a new liquidity.
    /// * `x_desired` - provided value of coins `X`.
    /// * `y_desired` - provided value of coins `Y`.
    /// * `x_min` - minimum of coins X expected.
    /// * `y_min` - minimum of coins Y expected.
    /// Returns both `X` and `Y` coins amounts.
    public fun calc_optimal_coin_values<X, Y>(
        pool:&mut Stable_Pool<X,Y>,
        x_desired: u64,
        y_desired: u64,
        x_min: u64,
        y_min: u64
    ): (u64, u64) {
        let (reserves_x, reserves_y) = (balance::value(&pool.token_x), balance::value(&pool.token_y));
        if (reserves_x == 0 && reserves_y == 0) {
            return (x_desired, y_desired)
        } else {
            let y_returned = convert_with_current_price(x_desired, reserves_x, reserves_y);
            if (y_returned <= y_desired) {
                // amount of `y` received from `x_desired` on a current price is less than `y_desired`
                assert!(y_returned >= y_min, ERR_INSUFFICIENT_Y_AMOUNT);
                return (x_desired, y_returned)
            } else {
                // not enough in `y_desired`, use it as a cap
                let x_returned = convert_with_current_price(y_desired, reserves_y, reserves_x);
                // ERR_OVERLIMIT_X should never occur here, added just in case
                assert!(x_returned <= x_desired, ERR_OVERLIMIT_X);
                assert!(x_returned >= x_min, ERR_INSUFFICIENT_X_AMOUNT);
                return (x_returned, y_desired)
            }
        }
    }

    public fun get_reserves_size<X,Y>(dex_ifo:&mut Dex_Stable_Info):(u64,u64){
        let pool = get_stable_pool<X,Y>(dex_ifo);
        let (reverse_x,reverse_y) = (balance::value(&pool.token_x),balance::value(&pool.token_y));
        (reverse_x,reverse_y)
    }


    /// Set fee for specific pool.
    public entry fun set_fee<X, Y>(pool:&mut Stable_Pool<X,Y>, dex_stable_info:&mut Dex_Stable_Info , fee: u64, ctx:&mut TxContext){
        let sender_address = tx_context::sender(ctx);
        assert!(sender_address == dex_stable_info.fee_to, ERR_NOT_ADMIN);
        pool.fee = fee;
    }

    /// Set DAO fee for specific pool.
    public entry fun set_dao_fee<X, Y>(pool:&mut Stable_Pool<X,Y>, dex_stable_info:&mut Dex_Stable_Info , dao_fee: u64, ctx:&mut TxContext){
        let sender_address = tx_context::sender(ctx);
        assert!(sender_address == dex_stable_info.fee_to, ERR_NOT_ADMIN);
        pool.dao_fee = dao_fee;
    }

    /// Get amount out for `amount_in` of X coins (see generic).
    /// So if Coins::USDC is X and Coins::USDT is Y, it will get amount of USDT you will get after swap `amount_x` USDC.
    /// !Important!: This function can eat a lot of gas if you querying it for stable curve pool, so be aware.
    /// We recommend to do implement such kind of logic offchain.
    /// * `amount_x` - amount to swap.
    /// Returns amount of `Y` coins getting after swap.
    public fun get_amount_out<X, Y>(
        amount_in: u64,
        reserve_x:u64,
        reserve_y:u64,
        scale_x:u64,
        scale_y:u64,
        fee_pct:u64,
        fee_scale:u64): u64 {
        get_coin_out_with_fees<X, Y>(
            amount_in,
            reserve_x,
            reserve_y,
            scale_x,
            scale_y,
            fee_pct,
            fee_scale
        )
    }

    /// Get coin amount out by passing amount in (include fees). Pass all data manually.
    /// * `coin_in` - exactly amount of coins to swap.
    /// * `reserve_in` - reserves of coin we are going to swap.
    /// * `reserve_out` - reserves of coin we are going to get.
    /// * `scale_in` - 10 pow by decimals amount of coin we going to swap.
    /// * `scale_out` - 10 pow by decimals amount of coin we going to get.
    /// Returns amount of coins out after swap.
    fun get_coin_out_with_fees<X, Y>(
        coin_in: u64,
        reserve_in_u128: u64,
        reserve_out_u128: u64,
        scale_in: u64,
        scale_out: u64,
        fee_pct:u64,
        fee_scale:u64
    ): u64 {
        let fee_multiplier = fee_scale - fee_pct;
        let coin_in_val_scaled = math::mul_to_u128(coin_in, fee_multiplier);
        let coin_in_val_after_fees = if (coin_in_val_scaled % (fee_scale as u128) != 0) {
            (coin_in_val_scaled / (fee_scale as u128)) + 1
        } else {
            coin_in_val_scaled / (fee_scale as u128)
        };

        (stable_curve::coin_out(
            coin_in_val_after_fees,
            scale_in,
            scale_out,
            (reserve_in_u128 as u128),
            (reserve_out_u128 as u128)
        ) as u64)
    }


    /// Get fee for specific pool together with denominator (numerator, denominator).
    public fun get_fees_config<X, Y>(pool:&mut Stable_Pool<X,Y>): (u64, u64) {
        (pool.fee,FEE_SCALE)
    }

    // Math.


    /// Return amount of liquidity (LP) need for `coin_in`.
    /// * `coin_in` - amount to swap.
    /// * `reserve_in` - reserves of coin to swap.
    /// * `reserve_out` - reserves of coin to get.
    public fun convert_with_current_price(coin_in: u64, reserve_in: u64, reserve_out: u64): u64 {
        assert!(coin_in > 0, ERR_WRONG_AMOUNT);
        assert!(reserve_in > 0 && reserve_out > 0, ERR_WRONG_RESERVE);

        // exchange_price = reserve_out / reserve_in_size
        // amount_returned = coin_in_val * exchange_price
        let res = (coin_in as u128) * (reserve_out as u128) / (reserve_in as u128);
        assert!(res <= MAX_U64, ERR_COIN_CONVERSION_OVERFLOW);
        (res as u64)
    }

    /// Get amount in for `amount_out` of X coins (see generic).
    /// So if Coins::USDT is X and Coins::USDC is Y, you pass how much USDC you want to get and
    /// it returns amount of USDT you have to swap (include fees).
    /// !Important!: This function can eat a lot of gas if you querying it for stable curve pool, so be aware.
    /// We recommend to do implement such kind of logic offchain.
    /// * `amount_x` - amount to swap.
    /// Returns amount of `X` coins needed.
    public fun get_amount_in<X, Y>(amount_out: u64,
                                   reserve_x:u64,
                                   reserve_y:u64,
                                   fee_pct:u64,
                                   fee_scale:u64,
                                   scale_x:u64,
                                   scale_y:u64): u64 {
        get_coin_in_with_fees<X, Y>(
            amount_out,
            reserve_y,
            reserve_x,
            scale_y,
            scale_x,
            fee_pct,
            fee_scale
        )
    }

    // Private functions (contains part of math).



    /// Get coin amount in by amount out. Pass all data manually.
    /// * `coin_out` - exactly amount of coins we want to get.
    /// * `reserve_out` - reserves of coin we are going to get.
    /// * `reserve_in` - reserves of coin we are going to swap.
    /// * `scale_in` - 10 pow by decimals amount of coin we swap.
    /// * `scale_out` - 10 pow by decimals amount of coin we get.
    ///
    /// This computation is a reverse of get_coin_out formula for uncorrelated assets:
    ///     y = x * (fee_scale - fee_pct) * ry / (rx + x * (fee_scale - fee_pct))
    ///
    /// solving it for x returns this formula:
    ///     x = y * rx / ((ry - y) * (fee_scale - fee_pct)) or
    ///     x = y * rx * (fee_scale) / ((ry - y) * (fee_scale - fee_pct)) which implemented in this function
    ///
    ///  For stable curve math described in `coin_in` func into `../libs/StableCurve.move`.
    ///
    /// Returns amount of coins needed for swap.
    fun get_coin_in_with_fees<X, Y>(
        coin_out: u64,
        reserve_out: u64,
        reserve_in: u64,
        scale_out: u64,
        scale_in: u64,
        fee_pct:u64,
        fee_scale:u64
    ): u64 {
        assert!(reserve_out > coin_out, ERR_INSUFFICIENT_Y_AMOUNT);
        let fee_multiplier = fee_scale - fee_pct;
        let reserve_in_u128 = (reserve_in as u128);
        let reserve_out_u128 = (reserve_out as u128);

        // let coin_in = stable_curve::coin_in(
        //     coin_out,
        //     scale_out,
        //     scale_in,
        //     reserve_out_u128,
        //     reserve_in_u128,
        // );
        // math::mul_div_up_u128((coin_in as u128), (fee_scale as u128), (fee_multiplier as u128))
        let coin_in = (stable_curve::coin_in(
            (coin_out as u128),
            scale_out,
            scale_in,
            reserve_out_u128,
            reserve_in_u128,
        ) as u64) + 1;
        math::mul_div(coin_in, fee_scale, fee_multiplier) + 1
    }



    public fun check_stable_pool_exist<X, Y>(dex_info: &Dex_Stable_Info): bool {
        let lb_x_y_name = get_lp_name<X, Y>();
        dynamic_object_field::exists_(&dex_info.id, lb_x_y_name)
    }

    public fun get_stable_pool<X, Y>(dex_info: &mut Dex_Stable_Info): &mut Stable_Pool<X, Y> {
        assert!(check_stable_pool_exist<X, Y>(dex_info), ERROR_POOL_NOT_EXIST);
        let lp_name = get_lp_name<X, Y>();
        dynamic_object_field::borrow_mut<string::String, Stable_Pool<X, Y>>(&mut dex_info.id, lp_name)
    }

    public fun add_stable_swap_event_internal<X, Y>(
        amount_x_in: u64,
        amount_y_in: u64,
        amount_x_out: u64,
        amount_y_out: u64,
        dex_info:&mut Dex_Stable_Info,
        ctx:&mut TxContext
    ) {
        let sender_addr = tx_context::sender(ctx);
        add_stable_swap_event_with_address_internal<X, Y>(sender_addr, amount_x_in, amount_y_in, amount_x_out, amount_y_out,dex_info);
    }

    fun add_stable_swap_event_with_address_internal<X, Y>(
        sender_addr: address,
        amount_x_in: u64,
        amount_y_in: u64,
        amount_x_out: u64,
        amount_y_out: u64,
        dex_info:&mut Dex_Stable_Info
    ) {
        if (sort_token_type<X, Y>()) {
            let pool = get_stable_pool<X,Y>(dex_info);
            add_stable_swap_event_with_address<X, Y>(sender_addr, amount_x_in, amount_y_in, amount_x_out, amount_y_out,pool);
        } else {
            let pool = get_stable_pool<Y,X>(dex_info);
            add_stable_swap_event_with_address<Y, X>(sender_addr, amount_y_in, amount_x_in, amount_y_out, amount_x_out,pool);
        }
    }

    public fun add_stable_swap_event_with_address<X, Y>(
        to:address,
        amount_x_in: u64,
        amount_y_in: u64,
        amount_x_out: u64,
        amount_y_out: u64,
        pool:&mut Stable_Pool<X,Y>
    ) {
        event::emit(Stable_Swap_Event<X,Y>{
            pool_id:object::uid_to_inner(&pool.id),
            user:to,
            token_x_in:get_token_name<X>(),
            amount_x_in,
            token_y_in:get_token_name<Y>(),
            amount_y_in,
            token_x_out:get_token_name<X>(),
            amount_x_out,
            token_y_out:get_token_name<Y>(),
            amount_y_out
        });
    }


}