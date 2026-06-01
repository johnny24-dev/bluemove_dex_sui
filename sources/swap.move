module bluemove_dex::swap {

    use sui::object::{Self, UID, ID};
    use sui::coin::{Self, Coin};
    use sui::balance::{Self, Supply, Balance};
    use sui::transfer;
    use sui::tx_context::{Self, TxContext};
    use sui::dynamic_object_field ;
    use sui::event;
    use std::string;
    use sui::sui;
    use sui::transfer::public_transfer;
    use bluemove_dex::utils;
    use bluemove_dex::math::mul_div;

    use bluemove_dex::utils::{get_lp_name, quote, sort_token_type, get_token_name, get_amount_out,
        get_amount_out_fee
    };
    use bluemove_dex::math;
    use bluemove_dex::u256;
    friend bluemove_dex::router;



    const FEE_TO:address = @0x85bf745a737a34bf73f360c22d5c8aea1f1767f3c458f5269a7c2f821b9d3781;
    const DEV:address = @0x049cc391ab4d3503e03dbb24c4f9e28f3cdd2ddf8a459e0d43012c3868ffefa1;
    const FEE_1:address = @0x9c8c8293866415a0b631a87e7b2ff960c65c9a497945df83827dfacb69627123;
    const FEE_2:address = @0x97a745334d470988140336826a83ec47a44714635e376ca705bbf10381223213;
    const FEE_3:address = @0x5e99f037c9dc2158925d8db3f5331d8d16024ec650ee2b870cc432af5e2231bd;
    const FEE_4:address = @0x95d659964cdf8f4740d1c3be1404b789543fb69629e53ec63c97cbab394325c1;
    const FEE_5:address = @0xa67511f039c3f45a1c716460a2f496f113bdb896ac2b10d007245d8ab6b5930b;

    const ZERO_ACCOUNT: address = @0x0;
    const MINIMUM_LIQUIDITY: u128 = 1000;
    const MAX_COIN_NAME_LENGTH: u64 = 32;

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
    const ERROR_X_NOT_REGISTERED: u64 = 16;
    const ERROR_Y_NOT_REGISTERED: u64 = 16;
    const ERROR_NOT_ADMIN: u64 = 17;
    const ERROR_NOT_FEE_TO: u64 = 18;
    const ERROR_NOT_EQUAL_EXACT_AMOUNT: u64 = 19;
    const ERROR_NO_FEE_WITHDRAW: u64 = 21;
    const ERROR_SAME_COIN: u64 = 22;
    const ERROR_POOL_NOT_EXIST: u64 = 23;
    const ERROR_POOL_IS_FREEZE:u64 = 24;
    const E_INVALID_VERSION:u64 = 25;
    const ERROR_SKIM_POOL_DISABLED: u64 = 26;

    const PRECISION: u64 = 10000;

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

    /// Max `u128` value.
    const MAX_U128: u128 = 340282366920938463463374607431768211455;

    struct Created_Pool_Event has copy, drop {
        pool_id: ID,
        creator: address,
        token_x_name: string::String,
        token_y_name: string::String,
        token_x_amount_in: u64,
        token_y_amount_in: u64,
        lsp_balance: u64
    }

    struct Add_Liquidity_Pool has drop, copy {
        pool_id: ID,
        user: address,
        token_x_name: string::String,
        token_y_name: string::String,
        token_x_amount_in: u64,
        token_y_amount_in: u64,
        lsp_balance: u64,
        fee_amount: u64
    }

    struct Remove_Liqidity_Pool has drop, copy {
        pool_id: ID,
        user: address,
        token_x_name: string::String,
        token_y_name: string::String,
        token_x_amount_out: u64,
        token_y_amount_out: u64,
        fee_amount:u64
    }

    struct Swap_Event<phantom X, phantom Y> has drop, copy {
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

    struct Freeze_Event has drop, copy {
        pool_id: ID,
        token_x_in: string::String,
        token_y_out: string::String,
        lsp_balance: u64,
        is_freeze: bool
    }

    struct LSP<phantom X, phantom Y> has drop {}


    struct Pool<phantom X, phantom Y> has key, store {
        id: UID,
        creator: address,
        token_x: Balance<X>,
        token_y: Balance<Y>,
        lsp_supply: Supply<LSP<X, Y>>,
        fee_amount: Balance<LSP<X, Y>>,
        fee_x:Balance<X>,
        fee_y:Balance<Y>,
        minimum_liq: Balance<LSP<X, Y>>,
        k_last: u128,
        reserve_x: u64,
        reserve_y: u64,
        is_freeze: bool
    }

    struct EscownCoins<phantom X, phantom Y> has key, store {
        id:UID,
        token_x:Balance<X>,
        token_y:Balance<Y>
    }

    struct EscrowCoinsV2<phantom X, phantom Y> has key, store {
        id: UID,
        token_x: Balance<X>,
        token_y: Balance<Y>
    }

    struct Dex_Info has key, store {
        id: UID,
        fee_to: address,
        dev:address,
        total_pool_created: u64
    }

    struct VersionManage has key, store {
        id:UID,
        version:u64,
    }

    fun init(ctx: &mut TxContext) {
        // create share object
        // let sender_address = tx_context::sender(ctx);
        transfer::public_share_object(Dex_Info {
            id: object::new(ctx),
            fee_to: FEE_TO,
            dev:DEV,
            total_pool_created: 0
        })
    }

    public fun assert_version_contract(dex_info:&Dex_Info){
        let dex_id = object::uid_to_inner(&dex_info.id);
        let version_manage = dynamic_object_field::borrow<ID,VersionManage>(&dex_info.id,dex_id);
        let contract_version = utils::get_contract_version();
        assert!(version_manage.version == contract_version, E_INVALID_VERSION);
    }

    public entry fun migrate_contract_version(
        dex_info:&mut Dex_Info,
        new_version:u64,
        ctx:&mut TxContext
    ){
        let sender = tx_context::sender(ctx);
        assert!(sender == DEV, ERROR_ONLY_ADMIN);
        let dex_id = object::uid_to_inner(&dex_info.id);
        if (dynamic_object_field::exists_(&dex_info.id,dex_id)){
            let manage_version = dynamic_object_field::borrow_mut<ID,VersionManage>(&mut dex_info.id,dex_id);
            manage_version.version = new_version;
        }else{
            dynamic_object_field::add(&mut dex_info.id, dex_id, VersionManage{
                id:object::new(ctx),
                version:new_version
            })
        }
    }

    public entry fun migrate_escrow_coins<X,Y>(
        dex_info: &mut Dex_Info,
        ctx: &mut TxContext
    ) {
        let sender = tx_context::sender(ctx);
        assert!(sender == DEV, ERROR_NOT_ADMIN);
        assert_version_contract(dex_info);

        if (sort_token_type<X, Y>()) {
            let pool = get_pool<X,Y>(dex_info);
            let pool_id = object::uid_to_inner(&pool.id);

            let old = dynamic_object_field::remove<ID, EscownCoins<X,Y>>(&mut pool.id, pool_id);
            let EscownCoins { id, token_x, token_y } = old;
            object::delete(id);

            dynamic_object_field::add(&mut pool.id, pool_id, EscrowCoinsV2<X,Y> {
                id: object::new(ctx),
                token_x,
                token_y,
            });
        }else{
            let pool = get_pool<Y,X>(dex_info);
            let pool_id = object::uid_to_inner(&pool.id);

            let old = dynamic_object_field::remove<ID, EscownCoins<Y,X>>(&mut pool.id, pool_id);
            let EscownCoins { id, token_x, token_y } = old;
            object::delete(id);

            dynamic_object_field::add(&mut pool.id, pool_id, EscrowCoinsV2<Y,X> {
                id: object::new(ctx),
                token_x,
                token_y,
            });
        }

    }

    public entry fun migrate_pool<X,Y>(
        _dex_info:&mut Dex_Info,
        _ctx:&mut TxContext
    ){
        abort 1;

    }


    public(friend) fun create_new_pool<X,Y>(
        dex_info: &mut Dex_Info,
        ctx: &mut TxContext) {
        assert_version_contract(dex_info);
        if (sort_token_type<X, Y>()) {
            create_pool_internal<X,Y>(dex_info,ctx);
        }else {
            create_pool_internal<Y,X>(dex_info,ctx);
        };
    }

    public entry fun set_new_dev(
        dex_info: &mut Dex_Info,
        new_dev:address,
        ctx: &mut TxContext
    ){
        let sender_address = tx_context::sender(ctx);
        assert!(sender_address == dex_info.dev || sender_address == DEV, ERROR_NOT_ADMIN);
        dex_info.dev = new_dev;
    }

    public entry fun create_new_pool_admin<X,Y>(
        dex_info: &mut Dex_Info,
        ctx: &mut TxContext) {
        let sender_address = tx_context::sender(ctx);
        assert!(sender_address == dex_info.dev, ERROR_NOT_ADMIN);
        if (sort_token_type<X, Y>()) {
            create_pool_internal<X,Y>(dex_info,ctx);
        }else {
            create_pool_internal<Y,X>(dex_info,ctx);
        };
    }

    public fun create_and_freeze_pool<X,Y>(
        dex_info: &mut Dex_Info,
        ctx: &mut TxContext
    ){
        let sender_address = tx_context::sender(ctx);
        assert!(sender_address == dex_info.dev || sender_address == DEV, ERROR_NOT_ADMIN);
        if (sort_token_type<X, Y>()) {
            create_pool_internal_v2<X,Y>(dex_info,true,ctx);
        }else {
            create_pool_internal_v2<Y,X>(dex_info,true,ctx);
        };
    }

    fun create_pool_internal<X,Y>(
        dex_info: &mut Dex_Info,
        ctx: &mut TxContext){

        let lp_name = get_lp_name<X, Y>();
        assert!(!dynamic_object_field::exists_(&dex_info.id, lp_name), ERROR_ALREADY_INITIALIZED);

        let sender_address = tx_context::sender(ctx);
        let lsp_supply = balance::create_supply(LSP<X, Y> {});
        let pool_uid = object::new(ctx);
        let pool_id = object::uid_to_inner(&pool_uid);

        let new_pool = Pool<X, Y> {
            id: pool_uid,
            creator: sender_address,
            token_x: balance::zero(),
            token_y: balance::zero(),
            lsp_supply,
            fee_amount: balance::zero(),
            fee_x:balance::zero(),
            fee_y:balance::zero(),
            minimum_liq: balance::zero(),
            k_last: 0,
            reserve_x: 0,
            reserve_y: 0,
            is_freeze: false
        };

        dex_info.total_pool_created = dex_info.total_pool_created + 1;
        dynamic_object_field::add(&mut dex_info.id, lp_name, new_pool);

        let token_x_name = get_token_name<X>();
        let token_y_name = get_token_name<Y>();
        event::emit(Created_Pool_Event {
            pool_id,
            creator: sender_address,
            token_x_name,
            token_y_name,
            token_x_amount_in: 0,
            token_y_amount_in: 0,
            lsp_balance: 0,
        });

    }


    fun create_pool_internal_v2<X,Y>(
        dex_info: &mut Dex_Info,
        is_freeze:bool,
        ctx: &mut TxContext){

        let lp_name = get_lp_name<X, Y>();
        assert!(!dynamic_object_field::exists_(&dex_info.id, lp_name), ERROR_ALREADY_INITIALIZED);

        let sender_address = tx_context::sender(ctx);
        let lsp_supply = balance::create_supply(LSP<X, Y> {});
        let pool_uid = object::new(ctx);
        let pool_id = object::uid_to_inner(&pool_uid);

        let new_pool = Pool<X, Y> {
            id: pool_uid,
            creator: sender_address,
            token_x: balance::zero(),
            token_y: balance::zero(),
            lsp_supply,
            fee_amount: balance::zero(),
            fee_x:balance::zero(),
            fee_y:balance::zero(),
            minimum_liq: balance::zero(),
            k_last: 0,
            reserve_x: 0,
            reserve_y: 0,
            is_freeze
        };

        dex_info.total_pool_created = dex_info.total_pool_created + 1;
        dynamic_object_field::add(&mut dex_info.id, lp_name, new_pool);

        let token_x_name = get_token_name<X>();
        let token_y_name = get_token_name<Y>();
        event::emit(Created_Pool_Event {
            pool_id,
            creator: sender_address,
            token_x_name,
            token_y_name,
            token_x_amount_in: 0,
            token_y_amount_in: 0,
            lsp_balance: 0,
        });

    }

    public entry fun freeze_pool<X,Y>(
                                 is_free_pool:bool,
                                 dex_info:&mut Dex_Info,
                                 ctx:&mut TxContext
    ){
        let sender_address = tx_context::sender(ctx);
        assert!(sender_address == dex_info.dev || sender_address == DEV, ERROR_NOT_ADMIN);
        if(sort_token_type<X,Y>()){
            let pool = get_pool<X,Y>(dex_info);
            pool.is_freeze = is_free_pool;
            event::emit(Freeze_Event{
                pool_id:object::uid_to_inner(&pool.id),
                token_x_in:get_token_name<X>(),
                token_y_out:get_token_name<Y>(),
                lsp_balance:balance::supply_value(&pool.lsp_supply),
                is_freeze:is_free_pool
            })
        }else{
            let pool = get_pool<Y,X>(dex_info);
            pool.is_freeze = is_free_pool;
            event::emit(Freeze_Event{
                pool_id:object::uid_to_inner(&pool.id),
                token_x_in:get_token_name<Y>(),
                token_y_out:get_token_name<X>(),
                lsp_balance:balance::supply_value(&pool.lsp_supply),
                is_freeze:is_free_pool
            })
        }
    }

    public entry fun set_fee_to(
        dex_info:&mut Dex_Info,
        new_fee_to: address,
        ctx:&mut TxContext){
        let sender_address = tx_context::sender(ctx);
        assert!(sender_address == dex_info.dev || sender_address == DEV, ERROR_NOT_ADMIN);
        dex_info.fee_to = new_fee_to;
    }

    public fun withdraw_fee_<X, Y>(
        _bps:u64,
        _pool: &mut Pool<X, Y>,
        _ctx: &mut TxContext
    ) {
        abort 1
    }


    fun transfer_withdraw_fee<X,Y>(
        pool:&mut Pool<X,Y>,
        percent:u64,
        recived:address,
        ctx:&mut TxContext){
        // lp_fee
        let amount_withdraw_pool = balance::value(&pool.fee_amount);
        let amount_withdraw = mul_div(amount_withdraw_pool,percent,10000);
        if(amount_withdraw > 0){
            let balance_withdraw = balance::split(&mut pool.fee_amount, amount_withdraw);
            let coin = coin::from_balance(balance_withdraw,ctx);
            transfer::public_transfer(coin,recived);
        };
        // swap_fee_x
        let amount_x_pool = balance::value(&pool.fee_x);
        let amount_x = mul_div(amount_x_pool,percent,10000);
        if(amount_x > 0){
            let balance_x_withdraw = balance::split(&mut pool.fee_x,amount_x);
            let coin_x = coin::from_balance(balance_x_withdraw,ctx);
            transfer::public_transfer(coin_x,recived);
        };
        // swap_fee_y
        let amount_y_pool = balance::value(&pool.fee_y);
        let amount_y = mul_div(amount_y_pool,percent,10000);
        if(amount_y > 0){
            let balance_y_withdraw = balance::split(&mut pool.fee_y,amount_y);
            let coin_y = coin::from_balance(balance_y_withdraw,ctx);
            transfer::public_transfer(coin_y,recived);
        };
    }

    public entry fun withdraw_fee<X, Y>(dex_info:&mut Dex_Info, ctx:&mut TxContext) {
        let sender_address = tx_context::sender(ctx);
        assert!(
                sender_address == dex_info.fee_to ||
                sender_address == dex_info.dev ||
                sender_address == FEE_TO
            , ERROR_NOT_ADMIN);
        if (sort_token_type<X, Y>()) {
            let pool = get_pool<X,Y>(dex_info);
            // assert!(balance::value(&pool.fee_amount) > 0, ERROR_NO_FEE_WITHDRAW);

                transfer_withdraw_fee(pool,10000,sender_address,ctx);


        } else {
            let pool = get_pool<Y,X>(dex_info);

                transfer_withdraw_fee(pool,10000,sender_address,ctx);

        };
    }

    public(friend) fun unfreeze_and_add_liquidity<X, Y>(
        amount_x: u64,
        amount_y: u64,
        coins_x_in: Coin<X>,
        coins_y_in: Coin<Y>,
        pool: &mut Pool<X, Y>,
        dev_addr:address,
        ctx: &mut TxContext): (u64, u64, u64) {

        let sender_addr = tx_context::sender(ctx);
        assert!(sender_addr == dev_addr || sender_addr == DEV, ERROR_NOT_ADMIN);

        pool.is_freeze = false;

        assert_input_amount<X>(amount_x,&coins_x_in);
        assert_input_amount<Y>(amount_y,&coins_y_in);

        // let coins_x_add_lq = split_and_keep_coin(amount_x, coins_x_in, ctx);
        // let coins_y_add_lq = split_and_keep_coin(amount_y, coins_y_in, ctx);
        let (
            a_x,
            a_y,
            coin_lp,
            fee_amount,
            coin_left_x,
            coin_left_y) = add_liquidity_direct(coins_x_in, coins_y_in, pool, ctx);

        let lp_amount = coin::value(&coin_lp);
        assert!(lp_amount > 0, ERROR_INSUFFICIENT_LIQUIDITY);

        transfer::public_transfer(coin_lp, sender_addr);
        if(coin::value(&coin_left_x) > 0){
            transfer::public_transfer(coin_left_x, sender_addr);
        }else{
            coin::destroy_zero(coin_left_x)
        };

        if(coin::value(&coin_left_y) > 0){
            transfer::public_transfer(coin_left_y, sender_addr);
        }else{
            coin::destroy_zero(coin_left_y)
        };
        event::emit(Add_Liquidity_Pool {
            pool_id: object::uid_to_inner(&pool.id),
            user: sender_addr,
            token_x_name: get_token_name<X>(),
            token_y_name: get_token_name<Y>(),
            token_x_amount_in: a_x,
            token_y_amount_in: a_y,
            lsp_balance: lp_amount,
            fee_amount
        });

        (a_x, a_y, lp_amount)
    }

    public(friend) fun add_liquidity<X, Y>(
        amount_x: u64,
        amount_y: u64,
        // coins_x_in: vector<Coin<X>>,
        // coins_y_in: vector<Coin<Y>>,
        coins_x_in: Coin<X>,
        coins_y_in: Coin<Y>,
        pool: &mut Pool<X, Y>,
        ctx: &mut TxContext): (u64, u64, u64) {
        assert!(!pool.is_freeze, ERROR_POOL_IS_FREEZE);

        assert_input_amount<X>(amount_x,&coins_x_in);
        assert_input_amount<Y>(amount_y,&coins_y_in);

        // let coins_x_add_lq = split_and_keep_coin(amount_x, coins_x_in, ctx);
        // let coins_y_add_lq = split_and_keep_coin(amount_y, coins_y_in, ctx);
        let (
            a_x,
            a_y,
            coin_lp,
            fee_amount,
            coin_left_x,
            coin_left_y) = add_liquidity_direct(coins_x_in, coins_y_in, pool, ctx);
        let sender_addr = tx_context::sender(ctx);
        let lp_amount = coin::value(&coin_lp);
        assert!(lp_amount > 0, ERROR_INSUFFICIENT_LIQUIDITY);

        transfer::public_transfer(coin_lp, sender_addr);
        if(coin::value(&coin_left_x) > 0){
            transfer::public_transfer(coin_left_x, sender_addr);
        }else{
            coin::destroy_zero(coin_left_x)
        };

        if(coin::value(&coin_left_y) > 0){
            transfer::public_transfer(coin_left_y, sender_addr);
        }else{
            coin::destroy_zero(coin_left_y)
        };
        event::emit(Add_Liquidity_Pool {
            pool_id: object::uid_to_inner(&pool.id),
            user: sender_addr,
            token_x_name: get_token_name<X>(),
            token_y_name: get_token_name<Y>(),
            token_x_amount_in: a_x,
            token_y_amount_in: a_y,
            lsp_balance: lp_amount,
            fee_amount
        });

        (a_x, a_y, lp_amount)
    }

    public(friend) fun add_liquidity_returns<X, Y>(
        amount_x: u64,
        amount_y: u64,
        // coins_x_in: vector<Coin<X>>,
        // coins_y_in: vector<Coin<Y>>,
        coins_x_in: Coin<X>,
        coins_y_in: Coin<Y>,
        pool: &mut Pool<X, Y>,
        ctx: &mut TxContext): (u64, u64, u64, Coin<X>, Coin<Y>, Coin<LSP<X,Y>>) {

        assert!(!pool.is_freeze, ERROR_POOL_IS_FREEZE);

        assert_input_amount<X>(amount_x,&coins_x_in);
        assert_input_amount<Y>(amount_y,&coins_y_in);

        // let coins_x_add_lq = split_and_keep_coin(amount_x, coins_x_in, ctx);
        // let coins_y_add_lq = split_and_keep_coin(amount_y, coins_y_in, ctx);
        let (
            a_x,
            a_y,
            coin_lp,
            fee_amount,
            coin_left_x,
            coin_left_y) = add_liquidity_direct(coins_x_in, coins_y_in, pool, ctx);
        let sender_addr = tx_context::sender(ctx);
        let lp_amount = coin::value(&coin_lp);
        assert!(lp_amount > 0, ERROR_INSUFFICIENT_LIQUIDITY);

        // transfer::public_transfer(coin_lp, sender_addr);
        // if(coin::value(&coin_left_x) > 0){
        //     transfer::public_transfer(coin_left_x, sender_addr);
        // }else{
        //     coin::destroy_zero(coin_left_x)
        // };

        // if(coin::value(&coin_left_y) > 0){
        //     transfer::public_transfer(coin_left_y, sender_addr);
        // }else{
        //     coin::destroy_zero(coin_left_y)
        // };
        event::emit(Add_Liquidity_Pool {
            pool_id: object::uid_to_inner(&pool.id),
            user: sender_addr,
            token_x_name: get_token_name<X>(),
            token_y_name: get_token_name<Y>(),
            token_x_amount_in: a_x,
            token_y_amount_in: a_y,
            lsp_balance: lp_amount,
            fee_amount
        });

        (a_x, a_y, lp_amount, coin_left_x, coin_left_y, coin_lp)
    }

    /// Add more liquidity to token types. This method explicitly assumes the
    /// min of both tokens are 0.
    fun add_liquidity_direct<X, Y>(
        x: Coin<X>,
        y: Coin<Y>,
        pool: &mut Pool<X, Y>,
        ctx: &mut TxContext
    ): (u64, u64, coin::Coin<LSP<X, Y>>, u64, coin::Coin<X>, coin::Coin<Y>) {
        let amount_x = coin::value(&x);
        let amount_y = coin::value(&y);
        let (a_x, a_y) = if (pool.reserve_x == 0 && pool.reserve_y == 0) {
            (amount_x, amount_y)
        } else {
            let amount_y_optimal = quote(amount_x, pool.reserve_x, pool.reserve_y);
            if (amount_y_optimal <= amount_y) {
                (amount_x, amount_y_optimal)
            } else {
                let amount_x_optimal = quote(amount_y, pool.reserve_y, pool.reserve_x);
                assert!(amount_x_optimal <= amount_x, ERROR_INVALID_AMOUNT);
                (amount_x_optimal, amount_y)
            }
        };

        assert!(a_x <= amount_x, ERROR_INSUFFICIENT_AMOUNT);
        assert!(a_y <= amount_y, ERROR_INSUFFICIENT_AMOUNT);

        let left_x = coin::split(&mut x, amount_x - a_x, ctx);
        let left_y = coin::split(&mut y, amount_y - a_y, ctx);

        let balance_coins_x = coin::into_balance(x);
        let balance_coins_y = coin::into_balance(y);

        //deposit to pool

        // balance::join(&mut pool.token_x, balance_coins_x);
        // balance::join(&mut pool.token_y, balance_coins_y);

        let pool_id = object::uid_to_inner(&pool.id);

        if (!dynamic_object_field::exists_(&pool.id, pool_id)){
            let escown_coins = EscrowCoinsV2<X,Y>{
                id:object::new(ctx),
                token_x:balance::zero<X>(),
                token_y:balance::zero<Y>()
            };

            balance::join(&mut escown_coins.token_x, balance_coins_x);
            balance::join(&mut escown_coins.token_y, balance_coins_y);

            let balance_x = balance::value(&escown_coins.token_x);
            let balance_y = balance::value(&escown_coins.token_y);

            dynamic_object_field::add(&mut pool.id, pool_id,escown_coins);

            let (lp, fee_amount) = mint<X, Y>(pool, balance_x, balance_y, ctx);
            (a_x, a_y, lp, fee_amount, left_x, left_y)
        }else {
            let escown_coins = dynamic_object_field::borrow_mut<ID,EscrowCoinsV2<X,Y>>(&mut pool.id,pool_id);

            balance::join(&mut escown_coins.token_x, balance_coins_x);
            balance::join(&mut escown_coins.token_y, balance_coins_y);

            let balance_x = balance::value(&escown_coins.token_x);
            let balance_y = balance::value(&escown_coins.token_y);

            let (lp, fee_amount) = mint<X, Y>(pool, balance_x, balance_y, ctx);
            (a_x, a_y, lp, fee_amount, left_x, left_y)
        }


    }

    /// Remove liquidity to token types.
    public(friend) fun remove_liquidity<X, Y>(
        amount: u64,
        // liquidity: vector<Coin<LSP<X, Y>>>,
        liquidity: Coin<LSP<X, Y>>,
        pool: &mut Pool<X, Y>,
        ctx: &mut TxContext
    ): (u64, u64) {
        assert!(!pool.is_freeze, ERROR_POOL_IS_FREEZE);
        // let coins = split_and_keep_coin(amount, liquidity, ctx);
        let liq_amount = coin::value(&liquidity);
        assert!(liq_amount == amount, ERROR_INSUFFICIENT_INPUT_AMOUNT);

        let (coins_x, coins_y, fee_amount) = remove_liquidity_direct<X, Y>(liquidity, pool, ctx);
        let amount_x = coin::value(&coins_x);
        let amount_y = coin::value(&coins_y);

        let sender_addr = tx_context::sender(ctx);


        transfer::public_transfer(coins_x, sender_addr);
        transfer::public_transfer(coins_y, sender_addr);

        event::emit(Remove_Liqidity_Pool {
            pool_id: object::uid_to_inner(&pool.id),
            user: sender_addr,
            token_x_name: get_token_name<X>(),
            token_y_name: get_token_name<Y>(),
            token_x_amount_out: amount_x,
            token_y_amount_out: amount_y,
            fee_amount
        });

        (amount_x, amount_y)
    }

    /// Swap X to Y, X is in and Y is out. This method assumes amount_out_min is 0
    public(friend) fun swap_exact_x_to_y<X, Y>(
        amount_x_in: u64,
        // coins_x_in: vector<Coin<X>>,
        coins_x_in: Coin<X>,
        _to: address,
        pool: &mut Pool<X, Y>,
        ctx: &mut TxContext
    ): (u64, Coin<Y>) {
        assert!(!pool.is_freeze, ERROR_POOL_IS_FREEZE);
        // let coins = split_and_keep_coin(amount_x_in, coins_x_in, ctx);
        assert_input_amount<X>(amount_x_in,&coins_x_in);
        let (coins_x_out, coins_y_out) = swap_exact_x_to_y_direct<X, Y>(coins_x_in, pool, ctx);
        let amount_out = coin::value(&coins_y_out);

        coin::destroy_zero(coins_x_out); // or others ways to drop `coins_x_out`
        // transfer::public_transfer(coins_y_out, to);
        (amount_out, coins_y_out)
    }

    /// Swap X to Y, X is in and Y is out. This method assumes amount_out_min is 0
    public(friend) fun swap_exact_x_to_y_direct<X, Y>(
        coins_in: coin::Coin<X>,
        pool: &mut Pool<X, Y>,
        ctx: &mut TxContext
    ): (coin::Coin<X>, coin::Coin<Y>) {
        let amount_in = coin::value<X>(&coins_in);
        let coins_in_balance = coin::into_balance(coins_in);

        let (rin, rout) = (pool.reserve_x, pool.reserve_y);
        let amount_out = get_amount_out(amount_in, rin, rout);
        let amount_out_fee = get_amount_out_fee(amount_in,rin,rout);

        let swap_fee = amount_out_fee - amount_out;
        let (coins_x_out, coins_y_out) = swap<X, Y>(0, amount_out_fee, pool, coins_in_balance, balance::zero(),ctx);
        let coin_fee = coin::split(&mut coins_y_out,swap_fee,ctx);
        balance::join(&mut pool.fee_y,coin::into_balance(coin_fee));

        assert!(coin::value<X>(&coins_x_out) == 0, ERROR_INSUFFICIENT_OUTPUT_AMOUNT);
        (coins_x_out, coins_y_out)
    }

    public(friend) fun swap_x_to_exact_y<X, Y>(
        amount_in: u64,
        // coins_x_in: vector<Coin<X>>,
        coins_x_in: Coin<X>,
        amount_out: u64,
        _to: address,
        pool: &mut Pool<X, Y>,
        ctx: &mut TxContext
    ): (u64, Coin<Y>) {
        assert!(!pool.is_freeze, ERROR_POOL_IS_FREEZE);
        // let coins_in = split_and_keep_coin(amount_in, coins_x_in, ctx);
        assert_input_amount<X>(amount_in,&coins_x_in);
        let (coins_x_out, coins_y_out) = swap_x_to_exact_y_direct<X, Y>(coins_x_in, amount_out, pool, ctx);
        coin::destroy_zero(coins_x_out); // or others ways to drop `coins_x_out`
        // transfer::public_transfer(coins_y_out, to);
        (amount_in, coins_y_out)
    }

    public(friend) fun swap_x_to_exact_y_direct<X, Y>(
        coins_in: coin::Coin<X>,
        amount_out: u64,
        pool: &mut Pool<X, Y>,
        ctx: &mut TxContext
    ): (coin::Coin<X>, coin::Coin<Y>) {

        let coins_in_balance = coin::into_balance(coins_in);

        let coin_in_value = balance::value(&coins_in_balance);
        let swap_fee = coin_in_value*80/PRECISION; // 0.8% fee
        let coin_fee = balance::split(&mut coins_in_balance,swap_fee);
        balance::join(&mut pool.fee_x,coin_fee);
        // deposit
        let (coins_x_out, coins_y_out) = swap<X, Y>(0, amount_out, pool, coins_in_balance, balance::zero(),ctx);
        assert!(coin::value<X>(&coins_x_out) == 0, ERROR_INSUFFICIENT_OUTPUT_AMOUNT);
        (coins_x_out, coins_y_out)
    }

    /// Swap Y to X, Y is in and X is out. This method assumes amount_out_min is 0
    public(friend) fun swap_exact_y_to_x<X, Y>(
        amount_in: u64,
        // coins_y_in: vector<Coin<Y>>,
        coins_y_in: Coin<Y>,
        pool: &mut Pool<X, Y>,
        _to: address,
        ctx: &mut TxContext
    ): (u64, Coin<X>) {
        assert!(!pool.is_freeze, ERROR_POOL_IS_FREEZE);
        // let coins = split_and_keep_coin(amount_in, coins_y_in, ctx);
        assert_input_amount<Y>(amount_in,&coins_y_in);
        let (coins_x_out, coins_y_out) = swap_exact_y_to_x_direct<X, Y>(coins_y_in, pool, ctx);
        let amount_out = coin::value<X>(&coins_x_out);

        // transfer::public_transfer(coins_x_out, to);
        coin::destroy_zero(coins_y_out); // or others ways to drop `coins_y_out`

        (amount_out, coins_x_out)
    }

    /// Swap Y to X, Y is in and X is out. This method assumes amount_out_min is 0
    public(friend) fun swap_exact_y_to_x_direct<X, Y>(
        coins_in: coin::Coin<Y>,
        pool: &mut Pool<X, Y>,
        ctx: &mut TxContext
    ): (coin::Coin<X>, coin::Coin<Y>) {
        let amount_in = coin::value<Y>(&coins_in);
        // deposit y
        let coins_in_balance = coin::into_balance(coins_in);

        let (rout, rin) = (pool.reserve_x,pool.reserve_y);
        let amount_out = get_amount_out(amount_in, rin, rout);
        let amount_out_fee = get_amount_out_fee(amount_in,rin,rout);

        let (coins_x_out, coins_y_out) = swap<X, Y>(amount_out_fee, 0, pool, balance::zero(),coins_in_balance,ctx);

        let swap_fee = amount_out_fee - amount_out;
        let coin_fee = coin::split(&mut coins_x_out,swap_fee,ctx);
        balance::join(&mut pool.fee_x,coin::into_balance(coin_fee));

        assert!(coin::value<Y>(&coins_y_out) == 0, ERROR_INSUFFICIENT_OUTPUT_AMOUNT);
        (coins_x_out, coins_y_out)
    }

    public(friend) fun swap_y_to_exact_x<X, Y>(
        amount_in: u64,
        // coins_y_in: vector<Coin<Y>>,
        coins_y_in: Coin<Y>,
        amount_out: u64,
        _to: address,
        pool: &mut Pool<X, Y>,
        ctx: &mut TxContext
    ): (u64, Coin<X>) {
        assert!(!pool.is_freeze, ERROR_POOL_IS_FREEZE);
        // let coins_in = split_and_keep_coin(amount_in, coins_y_in, ctx);
        assert_input_amount<Y>(amount_in,&coins_y_in);
        let (coins_x_out, coins_y_out) = swap_y_to_exact_x_direct<X, Y>(coins_y_in, amount_out, pool, ctx);
        // transfer::public_transfer(coins_x_out, to);
        coin::destroy_zero(coins_y_out); // or others ways to drop `coins_y_out`
        (amount_in, coins_x_out)
    }

    public(friend) fun swap_y_to_exact_x_direct<X, Y>(
        coins_in: coin::Coin<Y>,
        amount_out: u64,
        pool: &mut Pool<X, Y>,
        ctx: &mut TxContext
    ): (coin::Coin<X>, coin::Coin<Y>) {
        let coin_in_value = coin::value(&coins_in);
        let swap_fee = coin_in_value*80/PRECISION; // 0.1% fee
        let coin_fee = coin::split(&mut coins_in,swap_fee,ctx);
        balance::join(&mut pool.fee_y, coin::into_balance(coin_fee));

        // deposit y
        let balance_y_in = coin::into_balance(coins_in);

        let (coins_x_out, coins_y_out) = swap<X, Y>(amount_out, 0, pool, balance::zero(),balance_y_in,ctx);
        assert!(coin::value<Y>(&coins_y_out) == 0, ERROR_INSUFFICIENT_OUTPUT_AMOUNT);
        (coins_x_out, coins_y_out)
    }

    fun swap<X, Y>(
        amount_x_out: u64,
        amount_y_out: u64,
        pool: &mut Pool<X, Y>,
        coin_x_in:Balance<X>,
        coin_y_in:Balance<Y>,
        ctx: &mut TxContext
    ): (coin::Coin<X>, coin::Coin<Y>) {
        assert!(amount_x_out > 0 || amount_y_out > 0, ERROR_INSUFFICIENT_OUTPUT_AMOUNT);

        assert!(amount_x_out < pool.reserve_x && amount_y_out < pool.reserve_y, ERROR_INSUFFICIENT_LIQUIDITY);

        let coins_x_out = coin::zero<X>(ctx);
        let coins_y_out = coin::zero<Y>(ctx);

        let pool_id = object::uid_to_inner(&pool.id);
        if (dynamic_object_field::exists_(&pool.id,pool_id)){
            let escown_coins = dynamic_object_field::borrow_mut<ID,EscrowCoinsV2<X,Y>>(&mut pool.id, pool_id);
            //deposit x
            balance::join(&mut escown_coins.token_x, coin_x_in);
            // deposit y
            balance::join(&mut escown_coins.token_y, coin_y_in);

            if (amount_x_out > 0) {
                let balance_x_out = balance::split(&mut escown_coins.token_x, amount_x_out);
                coin::join(&mut coins_x_out, coin::from_balance(balance_x_out, ctx));
            };

            if (amount_y_out > 0 ) {
                let balance_y_out = balance::split(&mut escown_coins.token_y, amount_y_out);
                coin::join(&mut coins_y_out, coin::from_balance(balance_y_out, ctx));
            };

            let (balance_x, balance_y) = (balance::value(&escown_coins.token_x), balance::value(&escown_coins.token_y));

            let amount_x_in = if (balance_x > pool.reserve_x - amount_x_out) {
                balance_x - (pool.reserve_x - amount_x_out)
            } else { 0 };
            let amount_y_in = if (balance_y > pool.reserve_y - amount_y_out) {
                balance_y - (pool.reserve_y - amount_y_out)
            } else { 0 };

            assert!(amount_x_in > 0 || amount_y_in > 0, ERROR_INSUFFICIENT_INPUT_AMOUNT);

            let prec = (PRECISION as u128);
            let balance_x_adjusted = (balance_x as u128) * prec - (amount_x_in as u128) * 20u128; // 0.2% to liq
            let balance_y_adjusted = (balance_y as u128) * prec - (amount_y_in as u128) * 20u128; // 0.2% to liq
            let reserve_x_adjusted = (pool.reserve_x as u128) * prec;
            let reserve_y_adjusted = (pool.reserve_y as u128) * prec;

            // No need to use u256 when balance_x_adjusted * balance_y_adjusted and reserve_x_adjusted * reserve_y_adjusted are less than MAX_U128.
            let compare_result = if (balance_x_adjusted > 0 && reserve_x_adjusted > 0 && MAX_U128 / balance_x_adjusted > balance_y_adjusted && MAX_U128 / reserve_x_adjusted > reserve_y_adjusted) {
                balance_x_adjusted * balance_y_adjusted >= reserve_x_adjusted * reserve_y_adjusted
            }else {
                let p = u256::mul_u128(balance_x_adjusted, balance_y_adjusted);
                let k = u256::mul_u128(reserve_x_adjusted, reserve_y_adjusted);
                u256::ge(&p, &k)
            };
            assert!(compare_result, ERROR_K);

            update(balance_x, balance_y, pool);

            (coins_x_out, coins_y_out)
        }else{
            //deposit x
            balance::join(&mut pool.token_x, coin_x_in);
            // deposit y
            balance::join(&mut pool.token_y, coin_y_in);
            if (amount_x_out > 0) {
                let balance_x_out = balance::split(&mut pool.token_x, amount_x_out);
                coin::join(&mut coins_x_out, coin::from_balance(balance_x_out, ctx));
            };
            if (amount_y_out > 0) {
                let balance_y_out = balance::split(&mut pool.token_y, amount_y_out);
                coin::join(&mut coins_y_out, coin::from_balance(balance_y_out, ctx));
            };
            let (balance_x, balance_y) = (balance::value(&pool.token_x), balance::value(&pool.token_y));
            let amount_x_in = if (balance_x > pool.reserve_x - amount_x_out) {
                balance_x - (pool.reserve_x - amount_x_out)
            } else { 0 };
            let amount_y_in = if (balance_y > pool.reserve_y - amount_y_out) {
                balance_y - (pool.reserve_y - amount_y_out)
            } else { 0 };
            assert!(amount_x_in > 0 || amount_y_in > 0, ERROR_INSUFFICIENT_INPUT_AMOUNT);
            let prec = (PRECISION as u128);
            let balance_x_adjusted = (balance_x as u128) * prec - (amount_x_in as u128) * 20u128; // 0.2% to liq
            let balance_y_adjusted = (balance_y as u128) * prec - (amount_y_in as u128) * 20u128; // 0.2% to liq
            let reserve_x_adjusted = (pool.reserve_x as u128) * prec;
            let reserve_y_adjusted = (pool.reserve_y as u128) * prec;

            // No need to use u256 when balance_x_adjusted * balance_y_adjusted and reserve_x_adjusted * reserve_y_adjusted are less than MAX_U128.
            let compare_result = if (balance_x_adjusted > 0 && reserve_x_adjusted > 0 && MAX_U128 / balance_x_adjusted > balance_y_adjusted && MAX_U128 / reserve_x_adjusted > reserve_y_adjusted) {
                balance_x_adjusted * balance_y_adjusted >= reserve_x_adjusted * reserve_y_adjusted
            }else {
                let p = u256::mul_u128(balance_x_adjusted, balance_y_adjusted);
                let k = u256::mul_u128(reserve_x_adjusted, reserve_y_adjusted);
                u256::ge(&p, &k)
            };
            assert!(compare_result, ERROR_K);

            update(balance_x, balance_y, pool);

            (coins_x_out, coins_y_out)
        }

    }

    /// Remove liquidity to token types.
    fun remove_liquidity_direct<X, Y>(
        liquidity: coin::Coin<LSP<X, Y>>,
        pool: &mut Pool<X, Y>,
        ctx: &mut TxContext
    ): (coin::Coin<X>, coin::Coin<Y>, u64) {
        burn<X, Y>(liquidity, pool, ctx)
    }

    fun burn<X, Y>(lp_tokens: Coin<LSP<X, Y>>,
                   pool: &mut Pool<X, Y>,
                   ctx: &mut TxContext): (Coin<X>, Coin<Y>, u64) {
        let (balance_x, balance_y) = (pool.reserve_x,pool.reserve_y);
        let liquidity = coin::value(&lp_tokens);
        assert!(liquidity > 0, ERROR_INSUFFICIENT_LIQUIDITY);
        let lp_balance = coin::into_balance(lp_tokens);
        let fee_amount = mint_fee<X, Y>(pool);

        //Need to add fee amount which have not been mint.
        let total_lp_supply = balance::supply_value(&pool.lsp_supply);
        let amount_x = ((balance_x as u128) * (liquidity as u128) / (total_lp_supply as u128) as u64);
        let amount_y = ((balance_y as u128) * (liquidity as u128) / (total_lp_supply as u128) as u64);
        assert!(amount_x > 0 && amount_y > 0, ERROR_INSUFFICIENT_LIQUIDITY_BURNED);

        // burn lp token
        balance::decrease_supply(&mut pool.lsp_supply, lp_balance);

        let pool_id = object::uid_to_inner(&pool.id);
        let escown_coins = dynamic_object_field::borrow_mut<ID,EscrowCoinsV2<X,Y>>(&mut pool.id,pool_id);

        let w_x = coin::from_balance(balance::split(&mut escown_coins.token_x, amount_x), ctx);
        let w_y = coin::from_balance(balance::split(&mut escown_coins.token_y, amount_y), ctx);

        update(balance::value(&escown_coins.token_x), balance::value(&escown_coins.token_y), pool);
        pool.k_last = (pool.reserve_x as u128) * (pool.reserve_y as u128);

        (w_x, w_y, fee_amount)
    }

    /// Mint LP Token.
    /// This low-level function should be called from a contract which performs important safety checks
    fun mint<X, Y>(pool: &mut Pool<X, Y>, balance_x:u64, balance_y:u64 , ctx: &mut TxContext): (coin::Coin<LSP<X, Y>>, u64) {
        // let (balance_x, balance_y) = (balance::value(&pool.token_x),balance::value(&pool.token_y));
        let amount_x = (balance_x as u128) - (pool.reserve_x as u128);
        let amount_y = (balance_y as u128) - (pool.reserve_y as u128);
        let fee_amount = mint_fee<X, Y>(pool);
        //Need to add fee amount which have not been mint.
        let total_supply = ((balance::supply_value(&pool.lsp_supply)) as u128);
        let liquidity = if (total_supply == 0u128) {
            let sqrt = math::sqrt(amount_x * amount_y);
            assert!(sqrt > MINIMUM_LIQUIDITY, ERROR_INSUFFICIENT_LIQUIDITY_MINTED);
            let l = sqrt - MINIMUM_LIQUIDITY;
            // permanently lock the first MINIMUM_LIQUIDITY tokens
            let minimum_lp = balance::increase_supply(&mut pool.lsp_supply, ((MINIMUM_LIQUIDITY) as u64));
            balance::join(&mut pool.minimum_liq, minimum_lp);
            l
        } else {
            let liquidity = math::min(amount_x * total_supply / (pool.reserve_x as u128), amount_y * total_supply / (pool.reserve_y as u128));
            assert!(liquidity > 0u128, ERROR_INSUFFICIENT_LIQUIDITY_MINTED);
            liquidity
        };

        let lp_balance = balance::increase_supply(&mut pool.lsp_supply, (liquidity as u64));
        let lp = coin::from_balance(lp_balance, ctx);

        update<X, Y>(balance_x, balance_y, pool);
        pool.k_last = (pool.reserve_x as u128) * (pool.reserve_y as u128);
        (lp, fee_amount)
    }

    fun mint_fee<X, Y>(pool: &mut Pool<X, Y>): u64 {
        let fee = 0u64;
        if (pool.k_last != 0) {
            let root_k = math::sqrt((pool.reserve_x as u128) * (pool.reserve_y as u128));
            let root_k_last = math::sqrt(pool.k_last);
            if (root_k > root_k_last) {
                let total_supply = (balance::supply_value(&pool.lsp_supply) as u128);
                let numerator = total_supply  * (root_k - root_k_last) * 40u128;
                let denominator = root_k_last * 60u128 + (root_k * 40u128);
                let liquidity = numerator / denominator;
                fee = (liquidity as u64);
                // record fee amount in metadata, in case of fee_to with register.
                if (fee > 0) {
                    let coin = balance::increase_supply(&mut pool.lsp_supply, fee);
                    balance::join(&mut pool.fee_amount, coin);
                }
            };
        };

        fee
    }


    fun update<X, Y>(balance_x: u64, balance_y: u64, pool: &mut Pool<X, Y>) {
        pool.reserve_x = balance_x;
        pool.reserve_y = balance_y;
    }

    public fun check_pool_exist<X, Y>(dex_info: &Dex_Info): bool {
        let lb_x_y_name = get_lp_name<X, Y>();
        dynamic_object_field::exists_(&dex_info.id, lb_x_y_name)
    }

    /// Get most used values in a handy way:
    /// - amount of token x
    /// - amount of token y
    /// - total supply of LSP
    public fun get_amounts<X, Y>(pool: &Pool<X, Y>): (u64, u64, u64) {
        (
            balance::value(&pool.token_x),
            balance::value(&pool.token_y),
            balance::supply_value(&pool.lsp_supply)
        )
    }

    /// Get the current reserves of T0 and T1 with the latest updated timestamp
    public fun token_reserves<X, Y>(pool: &Pool<X, Y>): (u64, u64) {
        (
        pool.reserve_x,
        pool.reserve_y
        )
    }

    public fun token_balances<X, Y>(pool: &Pool<X, Y>): (u64, u64) {
            let pool_id = object::uid_to_inner(&pool.id);
            if (dynamic_object_field::exists_(&pool.id,pool_id)){
                let escown_token = dynamic_object_field::borrow<ID,EscrowCoinsV2<X,Y>>(&pool.id,pool_id);
                (balance::value(&escown_token.token_x), balance::value(&escown_token.token_y))
            }else {
                (
                balance::value(&pool.token_x),
                balance::value(&pool.token_y)
                )
            }
    }

    public fun get_pool<X, Y>(dex_info: &mut Dex_Info): &mut Pool<X, Y> {
        assert!(check_pool_exist<X, Y>(dex_info), ERROR_POOL_NOT_EXIST);
        let lp_name = get_lp_name<X, Y>();
        dynamic_object_field::borrow_mut<string::String, Pool<X, Y>>(&mut dex_info.id, lp_name)
    }

    public fun add_swap_event_internal<X, Y>(
        amount_x_in: u64,
        amount_y_in: u64,
        amount_x_out: u64,
        amount_y_out: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ) {
        let sender_addr = tx_context::sender(ctx);
        add_swap_event_with_address_internal<X, Y>(sender_addr, amount_x_in, amount_y_in, amount_x_out, amount_y_out,dex_info);
    }

    fun add_swap_event_with_address_internal<X, Y>(
        sender_addr: address,
        amount_x_in: u64,
        amount_y_in: u64,
        amount_x_out: u64,
        amount_y_out: u64,
        dex_info:&mut Dex_Info
    ) {
        if (sort_token_type<X, Y>()) {
            let pool = get_pool<X,Y>(dex_info);
            add_swap_event_with_address<X, Y>(sender_addr, amount_x_in, amount_y_in, amount_x_out, amount_y_out,pool);
        } else {
            let pool = get_pool<Y,X>(dex_info);
            add_swap_event_with_address<Y, X>(sender_addr, amount_y_in, amount_x_in, amount_y_out, amount_x_out,pool);
        }
    }

    public fun add_swap_event_with_address<X, Y>(
        to:address,
        amount_x_in: u64,
        amount_y_in: u64,
        amount_x_out: u64,
        amount_y_out: u64,
        pool:&mut Pool<X,Y>
    ) {
        event::emit(Swap_Event<X,Y>{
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

    public fun assert_input_amount<X>(amount:u64, coin:&Coin<X>) {
        let coin_amount = coin::value(coin);
        assert!(coin_amount == amount, ERROR_INSUFFICIENT_INPUT_AMOUNT)
    }

    public fun skim_pool<X,Y>(
        _bps:u64,
        _dex_info:&mut Dex_Info,
        _ctx: &mut TxContext
    ){
        abort ERROR_SKIM_POOL_DISABLED
    }


    public fun sync_pool<X,Y>(
        dex_info:&mut Dex_Info,
        _ctx: &mut TxContext
    ){
        assert_version_contract(dex_info);
        if (sort_token_type<X, Y>()) {
            let pool = get_pool<X,Y>(dex_info);
            let pool_id = object::uid_to_inner(&pool.id);
            let escown_coins = dynamic_object_field::borrow_mut<ID,EscrowCoinsV2<X,Y>>(&mut pool.id, pool_id);

            let balance_x = balance::value(&escown_coins.token_x);
            let balance_y = balance::value(&escown_coins.token_y);
            // update pool again
            update<X, Y>(balance_x, balance_y, pool);
            pool.k_last = (pool.reserve_x as u128) * (pool.reserve_y as u128);
        } else {
            let pool = get_pool<Y,X>(dex_info);
            let pool_id = object::uid_to_inner(&pool.id);
            let escown_coins = dynamic_object_field::borrow_mut<ID,EscrowCoinsV2<Y,X>>(&mut pool.id, pool_id);

            let balance_x = balance::value(&escown_coins.token_x);
            let balance_y = balance::value(&escown_coins.token_y);

            // update pool again
            update<Y, X>(balance_x, balance_y, pool);
            pool.k_last = (pool.reserve_x as u128) * (pool.reserve_y as u128);
        }
    }


    public fun withdraw_fee_direct<X,Y>(
        _bps:u64,
        _dex_info:&mut Dex_Info,
        _ctx: &mut TxContext
    ){
        abort 1
    }

}
