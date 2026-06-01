module bluemove_dex::router {
    use bluemove_dex::swap;
    use bluemove_dex::utils::{sort_token_type, get_amount_in, get_token_name};
    use sui::coin::Coin;
    use bluemove_dex::swap::{Dex_Info, get_pool, LSP, add_swap_event_internal, check_pool_exist, create_new_pool, assert_input_amount};
    // use move_pump::move_pump::{check_pool_exist as movepump_check, Configuration};
    use sui::tx_context::TxContext;
    use sui::tx_context;
    use sui::coin;
    use sui::transfer;
    use sui::pay;
    use sui::sui::SUI;

    /// Output amount is less than required
    const E_OUTPUT_LESS_THAN_MIN: u64 = 0;
    /// Require Input amount is more than max limit
    const E_INPUT_MORE_THAN_MAX: u64 = 1;
    /// Insufficient X
    const E_INSUFFICIENT_X_AMOUNT: u64 = 2;
    /// Insufficient Y
    const E_INSUFFICIENT_Y_AMOUNT: u64 = 3;
    /// Pair is not created
    const E_PAIR_NOT_CREATED: u64 = 4;

    const E_NOT_ALLOWED:u64 = 5;


    const BOT_ADD_LIQUIDITY:address = @0x1937f2c5ce1cbab08893b63945c20cde349e4a7850eea317b965ff8da383c80e;

    /// Add Liquidity, create pair if it's needed
    public entry fun add_liquidity<X, Y>(
        amount_x_desired: u64,
        // coins_x_desired:vector<Coin<X>>,
        coins_x_desired:Coin<X>,
        amount_y_desired: u64,
        // coins_y_desired:vector<Coin<Y>>,
        coins_y_desired:Coin<Y>,
        amount_x_min: u64,
        amount_y_min: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ) {
        swap::assert_version_contract(dex_info);
        if(!(check_pool_exist<X,Y>(dex_info) || check_pool_exist<Y,X>(dex_info))){
            create_new_pool<X,Y>(dex_info,ctx);
        };

        let amount_x;
        let amount_y;
        let _lp_amount;
        if (sort_token_type<X, Y>()) {
            let pool = get_pool<X,Y>(dex_info);
            (amount_x, amount_y, _lp_amount) = swap::add_liquidity<X, Y>(amount_x_desired, amount_y_desired,coins_x_desired,coins_y_desired,pool,ctx);
            assert!(amount_x >= amount_x_min, E_INSUFFICIENT_X_AMOUNT);
            assert!(amount_y >= amount_y_min, E_INSUFFICIENT_Y_AMOUNT);
        } else {
            let pool = get_pool<Y,X>(dex_info);
            (amount_y, amount_x, _lp_amount) = swap::add_liquidity<Y, X>(amount_y_desired, amount_x_desired,coins_y_desired,coins_x_desired,pool,ctx);
            assert!(amount_x >= amount_x_min, E_INSUFFICIENT_X_AMOUNT);
            assert!(amount_y >= amount_y_min, E_INSUFFICIENT_Y_AMOUNT);
        };
    }

    public fun unfreeze_and_add_liquidity<X, Y>(
        amount_x_desired: u64,
        // coins_x_desired:vector<Coin<X>>,
        coins_x_desired:Coin<X>,
        amount_y_desired: u64,
        // coins_y_desired:vector<Coin<Y>>,
        coins_y_desired:Coin<Y>,
        amount_x_min: u64,
        amount_y_min: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ) {
        swap::assert_version_contract(dex_info);
        if(!(check_pool_exist<X,Y>(dex_info) || check_pool_exist<Y,X>(dex_info))){
            create_new_pool<X,Y>(dex_info,ctx);
        };

        let amount_x;
        let amount_y;
        let _lp_amount;
        if (sort_token_type<X, Y>()) {
            let pool = get_pool<X,Y>(dex_info);
            (amount_x, amount_y, _lp_amount) = swap::unfreeze_and_add_liquidity<X, Y>(amount_x_desired, amount_y_desired,coins_x_desired,coins_y_desired,pool,BOT_ADD_LIQUIDITY,ctx);
            assert!(amount_x >= amount_x_min, E_INSUFFICIENT_X_AMOUNT);
            assert!(amount_y >= amount_y_min, E_INSUFFICIENT_Y_AMOUNT);
        } else {
            let pool = get_pool<Y,X>(dex_info);
            (amount_y, amount_x, _lp_amount) = swap::unfreeze_and_add_liquidity<Y, X>(amount_y_desired, amount_x_desired,coins_y_desired,coins_x_desired,pool,BOT_ADD_LIQUIDITY,ctx);
            assert!(amount_x >= amount_x_min, E_INSUFFICIENT_X_AMOUNT);
            assert!(amount_y >= amount_y_min, E_INSUFFICIENT_Y_AMOUNT);
        };
    }

    // public entry fun add_liquidity_v2<X, Y>(
    //     amount_x_desired: u64,
    //     // coins_x_desired:vector<Coin<X>>,
    //     coins_x_desired:Coin<X>,
    //     amount_y_desired: u64,
    //     // coins_y_desired:vector<Coin<Y>>,
    //     coins_y_desired:Coin<Y>,
    //     amount_x_min: u64,
    //     amount_y_min: u64,
    //     dex_info:&mut Dex_Info,
    //     movepump_config:&Configuration,
    //     ctx:&mut TxContext
    // ) {
    //     swap::assert_version_contract(dex_info);
    //     let sender = tx_context::sender(ctx);
    //     if(!(check_pool_exist<X,Y>(dex_info) || check_pool_exist<Y,X>(dex_info))){
    //             if(get_token_name<X>() == get_token_name<SUI>()){
    //                if (movepump_check<Y>(movepump_config,ctx)){
    //                    assert!(sender == BOT_ADD_LIQUIDITY, E_NOT_ALLOWED);
    //                };
    //                 create_new_pool<X,Y>(dex_info,ctx);
    //
    //             }else if (get_token_name<Y>() == get_token_name<SUI>()){
    //                 if (movepump_check<X>(movepump_config,ctx)){
    //                     assert!(sender == BOT_ADD_LIQUIDITY, E_NOT_ALLOWED);
    //                 };
    //                 create_new_pool<Y,X>(dex_info,ctx);
    //
    //             }else{
    //                 create_new_pool<X,Y>(dex_info,ctx);
    //             }
    //     };
    //
    //     let amount_x;
    //     let amount_y;
    //     let _lp_amount;
    //     if (sort_token_type<X, Y>()) {
    //         let pool = get_pool<X,Y>(dex_info);
    //         (amount_x, amount_y, _lp_amount) = swap::add_liquidity<X, Y>(amount_x_desired, amount_y_desired,coins_x_desired,coins_y_desired,pool,ctx);
    //         assert!(amount_x >= amount_x_min, E_INSUFFICIENT_X_AMOUNT);
    //         assert!(amount_y >= amount_y_min, E_INSUFFICIENT_Y_AMOUNT);
    //     } else {
    //         let pool = get_pool<Y,X>(dex_info);
    //         (amount_y, amount_x, _lp_amount) = swap::add_liquidity<Y, X>(amount_y_desired, amount_x_desired,coins_y_desired,coins_x_desired,pool,ctx);
    //         assert!(amount_x >= amount_x_min, E_INSUFFICIENT_X_AMOUNT);
    //         assert!(amount_y >= amount_y_min, E_INSUFFICIENT_Y_AMOUNT);
    //     };
    // }

    /// Add Liquidity, create pair if it's needed
    public fun add_liquidity_returns<X, Y>(
        amount_x_desired: u64,
        // coins_x_desired:vector<Coin<X>>,
        coins_x_desired:Coin<X>,
        amount_y_desired: u64,
        // coins_y_desired:vector<Coin<Y>>,
        coins_y_desired:Coin<Y>,
        amount_x_min: u64,
        amount_y_min: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ):(Coin<X>,Coin<Y>,Coin<LSP<X,Y>>) {
        swap::assert_version_contract(dex_info);
        if(!(check_pool_exist<X,Y>(dex_info) || check_pool_exist<Y,X>(dex_info))){
            create_new_pool<X,Y>(dex_info,ctx);
        };
        let pool = get_pool<X,Y>(dex_info);
        let (amount_x, amount_y, _lp_amount, coin_left_x, coin_left_y, coin_lp) = swap::add_liquidity_returns<X, Y>(amount_x_desired, amount_y_desired,coins_x_desired,coins_y_desired,pool,ctx);
        assert!(amount_x >= amount_x_min, E_INSUFFICIENT_X_AMOUNT);
        assert!(amount_y >= amount_y_min, E_INSUFFICIENT_Y_AMOUNT);
        (coin_left_x,coin_left_y,coin_lp)
    }

    // public fun add_liquidity_returns_v2<X, Y>(
    //     amount_x_desired: u64,
    //     // coins_x_desired:vector<Coin<X>>,
    //     coins_x_desired:Coin<X>,
    //     amount_y_desired: u64,
    //     // coins_y_desired:vector<Coin<Y>>,
    //     coins_y_desired:Coin<Y>,
    //     amount_x_min: u64,
    //     amount_y_min: u64,
    //     dex_info:&mut Dex_Info,
    //     movepump_config:&Configuration,
    //     ctx:&mut TxContext
    // ):(Coin<X>,Coin<Y>,Coin<LSP<X,Y>>) {
    //     swap::assert_version_contract(dex_info);
    //     let sender = tx_context::sender(ctx);
    //     if(!(check_pool_exist<X,Y>(dex_info) || check_pool_exist<Y,X>(dex_info))){
    //         if(get_token_name<X>() == get_token_name<SUI>()){
    //             if (movepump_check<Y>(movepump_config,ctx)){
    //                 assert!(sender == BOT_ADD_LIQUIDITY, E_NOT_ALLOWED);
    //             };
    //             create_new_pool<X,Y>(dex_info,ctx);
    //
    //         }else if (get_token_name<Y>() == get_token_name<SUI>()){
    //             if (movepump_check<X>(movepump_config,ctx)){
    //                 assert!(sender == BOT_ADD_LIQUIDITY, E_NOT_ALLOWED);
    //             };
    //             create_new_pool<Y,X>(dex_info,ctx);
    //
    //         }else{
    //             create_new_pool<X,Y>(dex_info,ctx);
    //         }
    //     };
    //     let pool = get_pool<X,Y>(dex_info);
    //     let (amount_x, amount_y, _lp_amount, coin_left_x, coin_left_y, coin_lp) = swap::add_liquidity_returns<X, Y>(amount_x_desired, amount_y_desired,coins_x_desired,coins_y_desired,pool,ctx);
    //     assert!(amount_x >= amount_x_min, E_INSUFFICIENT_X_AMOUNT);
    //     assert!(amount_y >= amount_y_min, E_INSUFFICIENT_Y_AMOUNT);
    //     (coin_left_x,coin_left_y,coin_lp)
    // }

    /// Remove Liquidity
    public entry fun remove_liquidity<X, Y>(
        liquidity: u64,
        // coins_lq:vector<Coin<LSP<X,Y>>>,
        coins_lq:Coin<LSP<X,Y>>,
        amount_x_min: u64,
        amount_y_min: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ) {
        swap::assert_version_contract(dex_info);
        let amount_x;
        let amount_y;
        let pool = get_pool<X,Y>(dex_info);
        (amount_x, amount_y) = swap::remove_liquidity<X, Y>(liquidity,coins_lq,pool,ctx);
        assert!(amount_x >= amount_x_min, E_INSUFFICIENT_X_AMOUNT);
        assert!(amount_y >= amount_y_min, E_INSUFFICIENT_Y_AMOUNT);
    }

    /// Swap exact input amount of X to maxiumin possible amount of Y
    public entry fun swap_exact_input<X, Y>(
        x_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        y_min_out: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ) {
        swap::assert_version_contract(dex_info);
        let sender_address = tx_context::sender(ctx);
        let (y_out,coin_y_out) = if (sort_token_type<X, Y>()) {
            let pool = get_pool<X,Y>(dex_info);
            let (amount, coin_out) = swap::swap_exact_x_to_y<X, Y>(x_in,coins_x_in,sender_address,pool,ctx);
            (amount, coin_out)
        } else {
            let pool = get_pool<Y,X>(dex_info);
            let (amount, coin_out) =  swap::swap_exact_y_to_x<Y, X>(x_in, coins_x_in,pool,sender_address,ctx);
            (amount, coin_out)
        };
        assert!(y_out >= y_min_out, E_OUTPUT_LESS_THAN_MIN);
        transfer::public_transfer(coin_y_out,sender_address);
        add_swap_event_internal<X,Y>(x_in,0,0,y_out,dex_info,ctx);
    }

    /// Swap exact input amount of X to maxiumin possible amount of Y
    public fun swap_exact_input_<X, Y>(
        x_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        y_min_out: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ) : Coin<Y> {
        swap::assert_version_contract(dex_info);
        let sender_address = tx_context::sender(ctx);
        let (y_out,coin_y_out) = if (sort_token_type<X, Y>()) {
            let pool = get_pool<X,Y>(dex_info);
            let (amount, coin_out) = swap::swap_exact_x_to_y<X, Y>(x_in,coins_x_in,sender_address,pool,ctx);
            (amount, coin_out)
        } else {
            let pool = get_pool<Y,X>(dex_info);
            let (amount, coin_out) =  swap::swap_exact_y_to_x<Y, X>(x_in, coins_x_in,pool,sender_address,ctx);
            (amount, coin_out)
        };
        assert!(y_out >= y_min_out, E_OUTPUT_LESS_THAN_MIN);
        // transfer::transfer(coin_y_out,sender_address);
        add_swap_event_internal<X,Y>(x_in,0,0,y_out,dex_info,ctx);
        coin_y_out
    }


    /// Swap miniumn possible amount of X to exact output amount of Y
    public entry fun swap_exact_output<X, Y>(
        y_out: u64,
        x_max_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ) {
        swap::assert_version_contract(dex_info);
        let sender_address = tx_context::sender(ctx);
        let (x_in, coin_out) = if (sort_token_type<X, Y>()) {
            let pool = get_pool<X,Y>(dex_info);
            let (rin, rout) = swap::token_reserves<X, Y>(pool);
            let y_out_fee = y_out * 10 / 10000;
            let amount_in = get_amount_in((y_out + y_out_fee), rin, rout);
            let coin_in = coin::split<X>(&mut coins_x_in,amount_in,ctx);
            pay::keep(coins_x_in,ctx);
            let (x_in, coin_out) = swap::swap_x_to_exact_y<X, Y>(amount_in,coin_in,y_out,sender_address,pool,ctx);
            (x_in, coin_out)
        } else {
            let pool = get_pool<Y,X>(dex_info);
            let (rout, rin) = swap::token_reserves<Y, X>(pool);
            let y_out_fee = y_out * 10 / 10000;
            let amount_in = get_amount_in((y_out + y_out_fee), rin, rout);
            let coin_in = coin::split<X>(&mut coins_x_in,amount_in,ctx);
            pay::keep(coins_x_in,ctx);
            let (x_in, coin_out)= swap::swap_y_to_exact_x<Y, X>(amount_in,coin_in,y_out,sender_address,pool,ctx);
            (x_in, coin_out)
        };
        assert!(x_in <= x_max_in, E_INPUT_MORE_THAN_MAX);
        transfer::public_transfer(coin_out,sender_address);
        add_swap_event_internal<X, Y>(x_in, 0, 0, y_out,dex_info,ctx);
    }

    /// Swap miniumn possible amount of X to exact output amount of Y
    public fun swap_exact_output_<X, Y>(
        y_out: u64,
        x_max_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ):Coin<Y> {
        swap::assert_version_contract(dex_info);
        let sender_address = tx_context::sender(ctx);
        let (x_in, coin_out) = if (sort_token_type<X, Y>()) {
            let pool = get_pool<X,Y>(dex_info);
            let (rin, rout) = swap::token_reserves<X, Y>(pool);
            let y_out_fee = y_out * 10 / 10000;
            let amount_in = get_amount_in((y_out + y_out_fee), rin, rout);
            let coin_in = coin::split<X>(&mut coins_x_in,amount_in,ctx);
            pay::keep(coins_x_in,ctx);
            let (x_in, coin_out) = swap::swap_x_to_exact_y<X, Y>(amount_in,coin_in,y_out,sender_address,pool,ctx);
            (x_in, coin_out)
        } else {
            let pool = get_pool<Y,X>(dex_info);
            let (rout, rin) = swap::token_reserves<Y, X>(pool);
            let y_out_fee = y_out * 10 / 10000;
            let amount_in = get_amount_in((y_out + y_out_fee), rin, rout);
            // let amount_in = get_amount_in(y_out, rin, rout);
            let coin_in = coin::split<X>(&mut coins_x_in,amount_in,ctx);
            pay::keep(coins_x_in,ctx);
            let (x_in, coin_out)= swap::swap_y_to_exact_x<Y, X>(amount_in,coin_in,y_out,sender_address,pool,ctx);
            (x_in, coin_out)
        };
        assert!(x_in <= x_max_in, E_INPUT_MORE_THAN_MAX);
        // transfer::public_transfer(coin_out,sender_address);
        add_swap_event_internal<X, Y>(x_in, 0, 0, y_out,dex_info,ctx);
        coin_out
    }

    /// Same as `swap_exact_input` with specify path: X -> Y -> Z
    public entry fun swap_exact_input_doublehop<X, Y, Z>(
        x_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        z_min_out: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ) {
        swap::assert_version_contract(dex_info);
        assert_input_amount<X>(x_in,&coins_x_in);
        let sender = tx_context::sender(ctx);
        let first_is_x_to_y: bool = sort_token_type<X, Y>();
        let second_is_y_to_z: bool = sort_token_type<Y, Z>();
         let (_, coin_z ) = swap_exact_input_double_internal<X, Y, Z>(first_is_x_to_y, second_is_y_to_z, x_in, coins_x_in, z_min_out,dex_info,ctx);
        transfer::public_transfer(coin_z, sender);
    }

    /// Same as `swap_exact_input` with specify path: X -> Y -> Z
    public fun swap_exact_input_doublehop_<X, Y, Z>(
        x_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        z_min_out: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ): Coin<Z> {
        swap::assert_version_contract(dex_info);
        assert_input_amount<X>(x_in,&coins_x_in);
        let first_is_x_to_y: bool = sort_token_type<X, Y>();
        let second_is_y_to_z: bool = sort_token_type<Y, Z>();
        let (_, coin_z ) = swap_exact_input_double_internal<X, Y, Z>(first_is_x_to_y, second_is_y_to_z, x_in, coins_x_in, z_min_out,dex_info,ctx);
        // transfer::public_transfer(coin_z, sender);
        coin_z
    }

    /// Same as `swap_exact_output` with specify path: X -> Y -> Z
    public entry fun swap_exact_output_doublehop<X, Y, Z>(
        z_out: u64,
        x_max_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ) {
        swap::assert_version_contract(dex_info);
        assert_input_amount<X>(x_max_in,&coins_x_in);
        let sender = tx_context::sender(ctx);

        let first_is_x_to_y: bool = sort_token_type<X, Y>();

        let second_is_y_to_z: bool = sort_token_type<Y, Z>();

        let (_, coin_z) = swap_exact_output_double_internal<X, Y, Z>(first_is_x_to_y, second_is_y_to_z, x_max_in, coins_x_in, z_out, dex_info, ctx);
        transfer::public_transfer(coin_z, sender);
    }

    /// Same as `swap_exact_output` with specify path: X -> Y -> Z
    public fun swap_exact_output_doublehop_<X, Y, Z>(
        z_out: u64,
        x_max_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ): Coin<Z> {
        swap::assert_version_contract(dex_info);
        assert_input_amount<X>(x_max_in,&coins_x_in);
        let first_is_x_to_y: bool = sort_token_type<X, Y>();

        let second_is_y_to_z: bool = sort_token_type<Y, Z>();

        let (_, coin_z) = swap_exact_output_double_internal<X, Y, Z>(first_is_x_to_y, second_is_y_to_z, x_max_in, coins_x_in, z_out, dex_info, ctx);
        // transfer::public_transfer(coin_z, sender);
        coin_z
    }

    /// Same as `swap_exact_input` with specify path: X -> Y -> Z -> A
    public entry fun swap_exact_input_triplehop<X, Y, Z, A>(
        x_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        a_min_out: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ) {
        swap::assert_version_contract(dex_info);
        assert_input_amount<X>(x_in,&coins_x_in);
        let sender = tx_context::sender(ctx);

        let first_is_x_to_y: bool = sort_token_type<X, Y>();

        let second_is_y_to_z: bool = sort_token_type<Y, Z>();

        let third_is_z_to_a: bool = sort_token_type<Z, A>();

        let (_, coin_a) = swap_exact_input_triple_internal<X, Y, Z, A>(first_is_x_to_y, second_is_y_to_z, third_is_z_to_a, x_in, coins_x_in, a_min_out, dex_info, ctx);
        transfer::public_transfer(coin_a,sender);
    }

    /// Same as `swap_exact_input` with specify path: X -> Y -> Z -> A
    public fun swap_exact_input_triplehop_<X, Y, Z, A>(
        x_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        a_min_out: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ): Coin<A> {
        swap::assert_version_contract(dex_info);
        assert_input_amount<X>(x_in,&coins_x_in);
        let first_is_x_to_y: bool = sort_token_type<X, Y>();

        let second_is_y_to_z: bool = sort_token_type<Y, Z>();

        let third_is_z_to_a: bool = sort_token_type<Z, A>();

        let (_, coin_a) = swap_exact_input_triple_internal<X, Y, Z, A>(first_is_x_to_y, second_is_y_to_z, third_is_z_to_a, x_in, coins_x_in, a_min_out, dex_info, ctx);
        // transfer::public_transfer(coin_a,sender);
        coin_a
    }

    /// Same as `swap_exact_output` with specify path: X -> Y -> Z -> A
    public entry fun swap_exact_output_triplehop<X, Y, Z, A>(
        a_out: u64,
        x_max_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ) {
        swap::assert_version_contract(dex_info);
        assert_input_amount<X>(x_max_in,&coins_x_in);
        let sender = tx_context::sender(ctx);
        let first_is_x_to_y: bool = sort_token_type<X, Y>();

        let second_is_y_to_z: bool = sort_token_type<Y, Z>();

        let third_is_z_to_a: bool = sort_token_type<Z, A>();

        let (_, coin_a) = swap_exact_output_triple_internal<X, Y, Z, A>(first_is_x_to_y, second_is_y_to_z, third_is_z_to_a, x_max_in, coins_x_in, a_out,dex_info,ctx);
        transfer::public_transfer(coin_a,sender);
    }

    /// Same as `swap_exact_output` with specify path: X -> Y -> Z -> A
    public fun swap_exact_output_triplehop_<X, Y, Z, A>(
        a_out: u64,
        x_max_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ): Coin<A> {
        swap::assert_version_contract(dex_info);
        assert_input_amount<X>(x_max_in,&coins_x_in);
        let first_is_x_to_y: bool = sort_token_type<X, Y>();

        let second_is_y_to_z: bool = sort_token_type<Y, Z>();

        let third_is_z_to_a: bool = sort_token_type<Z, A>();

        let (_, coin_a) = swap_exact_output_triple_internal<X, Y, Z, A>(first_is_x_to_y, second_is_y_to_z, third_is_z_to_a, x_max_in, coins_x_in, a_out,dex_info,ctx);
        // transfer::public_transfer(coin_a,sender);
        coin_a
    }

    /// Same as `swap_exact_input` with specify path: X -> Y -> Z -> A -> B
    public entry fun swap_exact_input_quadruplehop<X, Y, Z, A, B>(
        x_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        b_min_out: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ) {
        swap::assert_version_contract(dex_info);
        assert_input_amount<X>(x_in,&coins_x_in);

        let sender = tx_context::sender(ctx);

        let first_is_x_to_y: bool = sort_token_type<X, Y>();

        let second_is_y_to_z: bool = sort_token_type<Y, Z>();

        let third_is_z_to_a: bool = sort_token_type<Z, A>();

        let fourth_is_a_to_b: bool = sort_token_type<A, B>();

        let (_, coin_b) = swap_exact_input_quadruple_internal<X, Y, Z, A, B>(first_is_x_to_y, second_is_y_to_z, third_is_z_to_a, fourth_is_a_to_b, x_in,coins_x_in, b_min_out, dex_info,ctx);
        transfer::public_transfer(coin_b,sender);
    }

    /// Same as `swap_exact_input` with specify path: X -> Y -> Z -> A -> B
    public fun swap_exact_input_quadruplehop_<X, Y, Z, A, B>(
        x_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        b_min_out: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ) : Coin<B>{
        swap::assert_version_contract(dex_info);
        assert_input_amount<X>(x_in,&coins_x_in);

        let first_is_x_to_y: bool = sort_token_type<X, Y>();

        let second_is_y_to_z: bool = sort_token_type<Y, Z>();

        let third_is_z_to_a: bool = sort_token_type<Z, A>();

        let fourth_is_a_to_b: bool = sort_token_type<A, B>();

        let (_, coin_b) = swap_exact_input_quadruple_internal<X, Y, Z, A, B>(first_is_x_to_y, second_is_y_to_z, third_is_z_to_a, fourth_is_a_to_b, x_in,coins_x_in, b_min_out, dex_info,ctx);
        // transfer::public_transfer(coin_b,sender);
        coin_b
    }

    /// Same as `swap_exact_output` with specify path: X -> Y -> Z -> A -> B
    public fun swap_exact_output_quadruplehop<X, Y, Z, A, B>(
        b_out: u64,
        x_max_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ){
        swap::assert_version_contract(dex_info);
        assert_input_amount<X>(x_max_in,&coins_x_in);

        let sender = tx_context::sender(ctx);

        let first_is_x_to_y: bool = sort_token_type<X, Y>();

        let second_is_y_to_z: bool = sort_token_type<Y, Z>();

        let third_is_z_to_a: bool = sort_token_type<Z, A>();

        let fourth_is_a_to_b = sort_token_type<A, B>();

        let (_, coin_b) = swap_exact_output_quadruple_internal<X, Y, Z, A, B>(first_is_x_to_y, second_is_y_to_z, third_is_z_to_a, fourth_is_a_to_b, x_max_in, coins_x_in,b_out,dex_info,ctx);
        transfer::public_transfer(coin_b,sender);
    }

    /// Same as `swap_exact_output` with specify path: X -> Y -> Z -> A -> B
    public fun swap_exact_output_quadruplehop_<X, Y, Z, A, B>(
        b_out: u64,
        x_max_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ) : Coin<B> {
        swap::assert_version_contract(dex_info);
        assert_input_amount<X>(x_max_in,&coins_x_in);

        let first_is_x_to_y: bool = sort_token_type<X, Y>();

        let second_is_y_to_z: bool = sort_token_type<Y, Z>();

        let third_is_z_to_a: bool = sort_token_type<Z, A>();

        let fourth_is_a_to_b = sort_token_type<A, B>();

        let (_, coin_b) = swap_exact_output_quadruple_internal<X, Y, Z, A, B>(first_is_x_to_y, second_is_y_to_z, third_is_z_to_a, fourth_is_a_to_b, x_max_in, coins_x_in,b_out,dex_info,ctx);
        // transfer::public_transfer(coin_b,sender);
        coin_b
    }

    fun swap_exact_output_quadruple_internal<X, Y, Z, A, B>(
        first_is_x_to_y: bool,
        second_is_y_to_z: bool,
        third_is_z_to_a: bool,
        fourth_is_a_to_b: bool,
        x_max_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        b_out: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ): (u64, Coin<B>) {
        let rin;
        let rout;

        let a_out = if (fourth_is_a_to_b) {
            let pool = get_pool<A,B>(dex_info);
            (rin, rout) = swap::token_reserves<A, B>(pool);
            get_amount_in(b_out, rin, rout)
        }else {
            let pool = get_pool<B,A>(dex_info);
            (rout, rin) = swap::token_reserves<B, A>(pool);
            get_amount_in(b_out, rin, rout)
        };

        let z_out = if (third_is_z_to_a) {
            let pool = get_pool<Z,A>(dex_info);
            (rin, rout) = swap::token_reserves<Z, A>(pool);
            get_amount_in(a_out, rin, rout)
        }else {
            let pool = get_pool<A,Z>(dex_info);
            (rout, rin) = swap::token_reserves<A, Z>(pool);
            get_amount_in(a_out, rin, rout)
        };

        let y_out = if (second_is_y_to_z) {
            let pool = get_pool<Y,Z>(dex_info);
            (rin, rout) = swap::token_reserves<Y, Z>(pool);
            get_amount_in(z_out, rin, rout)
        }else {
            let pool = get_pool<Z,Y>(dex_info);
            (rout, rin) = swap::token_reserves<Z, Y>(pool);
            get_amount_in(z_out, rin, rout)
        };
        let y_out_fee = y_out * 10 / 10000;
        let x_in = if (first_is_x_to_y) {
            let pool = get_pool<X,Y>(dex_info);
            (rin, rout) = swap::token_reserves<X, Y>(pool);
            get_amount_in((y_out + y_out_fee), rin, rout)
        }else {
            let pool = get_pool<Y,X>(dex_info);
            (rout, rin) = swap::token_reserves<Y, X>(pool);
            get_amount_in((y_out + y_out_fee), rin, rout)
        };

        assert!(x_in <= x_max_in, E_INPUT_MORE_THAN_MAX);

        // let coin_x = split_and_keep_coin(x_in,coins_x_in,ctx);

        let coin_x = coin::split(&mut coins_x_in, x_in, ctx);
        pay::keep(coins_x_in, ctx);

        let coin_y = get_intermediate_output_x_to_exact_y<X, Y>(first_is_x_to_y, coin_x, y_out,dex_info,ctx);
        let coin_z = get_intermediate_output_x_to_exact_y<Y, Z>(second_is_y_to_z, coin_y, z_out,dex_info,ctx);
        let coin_a = get_intermediate_output_x_to_exact_y<Z, A>(third_is_z_to_a, coin_z, a_out,dex_info,ctx);
        let coin_b = get_intermediate_output_x_to_exact_y<A, B>(fourth_is_a_to_b, coin_a, b_out,dex_info,ctx);

        let coin_b_amt = coin::value(&coin_b);
        // deposit coin_b
        // transfer::public_transfer(coin_b,sender_addr);

        add_swap_event_internal<X, Y>(x_in, 0, 0, y_out,dex_info,ctx);
        add_swap_event_internal<Y, Z>(y_out, 0, 0, z_out,dex_info,ctx);
        add_swap_event_internal<Z, A>(z_out, 0, 0, a_out,dex_info,ctx);
        add_swap_event_internal<A, B>(a_out, 0, 0, coin_b_amt,dex_info,ctx);
        (coin_b_amt, coin_b)
    }

    fun swap_exact_input_quadruple_internal<X, Y, Z, A, B>(
        first_is_x_to_y: bool,
        second_is_y_to_z: bool,
        third_is_z_to_a: bool,
        fourth_is_a_to_b: bool,
        x_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        b_min_out: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ): (u64, Coin<B>) {
        // let coin_x = split_and_keep_coin(x_in,coins_x_in,ctx);
        let coin_y = get_intermediate_output<X, Y>(first_is_x_to_y, coins_x_in,dex_info,ctx);
        let coins_y_out = coin::value(&coin_y);

        let coin_z = get_intermediate_output<Y, Z>(second_is_y_to_z, coin_y,dex_info,ctx);
        let coins_z_out = coin::value(&coin_z);

        let coin_a = get_intermediate_output<Z, A>(third_is_z_to_a, coin_z,dex_info,ctx);
        let coin_a_out = coin::value(&coin_a);

        let coin_b = get_intermediate_output<A, B>(fourth_is_a_to_b, coin_a,dex_info,ctx);
        let coin_b_amt = coin::value(&coin_b);

        assert!(coin_b_amt >= b_min_out, E_OUTPUT_LESS_THAN_MIN);
        // deposit coin_b
        // transfer::public_transfer(coin_b,sender_addr);

        add_swap_event_internal<X, Y>(x_in, 0, 0, coins_y_out,dex_info,ctx);
        add_swap_event_internal<Y, Z>(coins_y_out, 0, 0, coins_z_out,dex_info,ctx);
        add_swap_event_internal<Z, A>(coins_z_out, 0, 0, coin_a_out,dex_info,ctx);
        add_swap_event_internal<A, B>(coin_a_out, 0, 0, coin_b_amt,dex_info,ctx);
        (coin_b_amt, coin_b)
    }

    fun swap_exact_output_triple_internal<X, Y, Z, A>(
        first_is_x_to_y: bool,
        second_is_y_to_z: bool,
        third_is_z_to_a: bool,
        x_max_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        a_out: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ): (u64, Coin<A>) {
        let rin;
        let rout;
        let z_out = if (third_is_z_to_a) {
            let pool = get_pool<Z,A>(dex_info);
            (rin, rout) = swap::token_reserves<Z, A>(pool);
            get_amount_in(a_out, rin, rout)
        }else {
            let pool = get_pool<A,Z>(dex_info);
            (rout, rin) = swap::token_reserves<A, Z>(pool);
            get_amount_in(a_out, rin, rout)
        };

        let y_out = if (second_is_y_to_z) {
            let pool = get_pool<Y,Z>(dex_info);
            (rin, rout) = swap::token_reserves<Y, Z>(pool);
            get_amount_in(z_out, rin, rout)
        }else {
            let pool = get_pool<Z,Y>(dex_info);
            (rout, rin) = swap::token_reserves<Z, Y>(pool);
            get_amount_in(z_out, rin, rout)
        };
        let y_out_fee = y_out * 10 / 10000;
        let x_in = if (first_is_x_to_y) {
            let pool = get_pool<X,Y>(dex_info);
            (rin, rout) = swap::token_reserves<X, Y>(pool);
            get_amount_in((y_out + y_out_fee), rin, rout)
        }else {
            let pool = get_pool<Y,X>(dex_info);
            (rout, rin) = swap::token_reserves<Y,X>(pool);
            get_amount_in((y_out + y_out_fee), rin, rout)
        };

        assert!(x_in <= x_max_in, E_INPUT_MORE_THAN_MAX);

        let coin_x = coin::split(&mut coins_x_in, x_in,ctx);
        pay::keep(coins_x_in,ctx);
        // let coin_x = split_and_keep_coin(x_in,coins_x_in,ctx);
        let coin_y = get_intermediate_output_x_to_exact_y<X, Y>(first_is_x_to_y, coin_x, y_out,dex_info,ctx);
        let coin_z = get_intermediate_output_x_to_exact_y<Y, Z>(second_is_y_to_z, coin_y, z_out,dex_info,ctx);
        let coin_a = get_intermediate_output_x_to_exact_y<Z, A>(third_is_z_to_a, coin_z, a_out,dex_info,ctx);

        let coin_a_amt = coin::value(&coin_a);

        // deposit coin_a
        // transfer::public_transfer(coin_a,sender_addr);

        add_swap_event_internal<X, Y>(x_in, 0, 0, y_out,dex_info,ctx);
        add_swap_event_internal<Y, Z>(y_out, 0, 0, z_out,dex_info,ctx);
        add_swap_event_internal<Z, A>(z_out, 0, 0, coin_a_amt,dex_info,ctx);
        (coin_a_amt, coin_a)
    }

    fun swap_exact_input_triple_internal<X, Y, Z, A>(
        first_is_x_to_y: bool,
        second_is_y_to_z: bool,
        third_is_z_to_a: bool,
        x_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        a_min_out: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ): (u64, Coin<A>) {
        // let coin_x = split_and_keep_coin(x_in,coins_x_in,ctx);
        let coin_y = get_intermediate_output<X, Y>(first_is_x_to_y, coins_x_in, dex_info, ctx);
        let coins_y_out = coin::value(&coin_y);

        let coin_z = get_intermediate_output<Y, Z>(second_is_y_to_z, coin_y,dex_info,ctx);
        let coins_z_out = coin::value(&coin_z);

        let coin_a = get_intermediate_output<Z, A>(third_is_z_to_a, coin_z,dex_info,ctx);

        let coin_a_amt = coin::value(&coin_a);

        assert!(coin_a_amt >= a_min_out, E_OUTPUT_LESS_THAN_MIN);

        // deposit coin_a
        // transfer::public_transfer(coin_a,sender_addr);

        add_swap_event_internal<X, Y>(x_in, 0, 0, coins_y_out,dex_info,ctx);
        add_swap_event_internal<Y, Z>(coins_y_out, 0, 0, coins_z_out,dex_info,ctx);
        add_swap_event_internal<Z, A>(coins_z_out, 0, 0, coin_a_amt,dex_info,ctx);
        (coin_a_amt, coin_a)
    }

    fun swap_exact_output_double_internal<X, Y, Z>(
        first_is_x_to_y: bool,
        second_is_y_to_z: bool,
        x_max_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        z_out: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ): (u64, Coin<Z>) {
        let rin;
        let rout;
        let y_out = if (second_is_y_to_z) {
            let pool = get_pool<Y,Z>(dex_info);
            (rin, rout) = swap::token_reserves<Y, Z>(pool);
            get_amount_in(z_out, rin, rout)
        }else {
            let pool = get_pool<Z,Y>(dex_info);
            (rout, rin) = swap::token_reserves<Z,Y>(pool);
            get_amount_in(z_out, rin, rout)
        };
        let y_out_fee = y_out * 10 / 10000;

        let x_in = if (first_is_x_to_y) {
            let pool = get_pool<X,Y>(dex_info);
            (rin, rout) = swap::token_reserves<X,Y>(pool);
            get_amount_in((y_out + y_out_fee), rin, rout)
        }else {
            let pool = get_pool<Y,X>(dex_info);
            (rout, rin) = swap::token_reserves<Y,X>(pool);
            get_amount_in((y_out + y_out_fee), rin, rout)
        };

        assert!(x_in <= x_max_in, E_INPUT_MORE_THAN_MAX);
        let coin_in = coin::split<X>(&mut coins_x_in,x_in,ctx);
        pay::keep(coins_x_in,ctx);

        let coin_y = get_intermediate_output_x_to_exact_y<X, Y>(first_is_x_to_y, coin_in, y_out,dex_info,ctx);
        let coin_z = get_intermediate_output_x_to_exact_y<Y, Z>(second_is_y_to_z, coin_y, z_out,dex_info,ctx);

        let coin_z_amt = coin::value(&coin_z);

        // transfer::public_transfer(coin_z,sender_addr);

        add_swap_event_internal<X, Y>(x_in, 0, 0, y_out,dex_info,ctx);
        add_swap_event_internal<Y, Z>(y_out, 0, 0, coin_z_amt,dex_info,ctx);
        (coin_z_amt, coin_z)
    }

    fun get_intermediate_output_x_to_exact_y<X, Y>(is_x_to_y: bool,
                                                   x_in: coin::Coin<X>,
                                                   amount_out: u64,
                                                   dex_info:&mut Dex_Info,
                                                   ctx:&mut TxContext): coin::Coin<Y> {
        if (is_x_to_y) {
            let pool = get_pool<X,Y>(dex_info);
            let (x_out, y_out) = swap::swap_x_to_exact_y_direct<X, Y>(x_in, amount_out,pool,ctx);
            coin::destroy_zero(x_out);
            y_out
        }
        else {
            let pool = get_pool<Y,X>(dex_info);
            let (y_out, x_out) = swap::swap_y_to_exact_x_direct<Y, X>(x_in, amount_out,pool,ctx);
            coin::destroy_zero(x_out);
            y_out
        }
    }

    fun swap_exact_input_double_internal<X, Y, Z>(
        first_is_x_to_y: bool,
        second_is_y_to_z: bool,
        x_in: u64,
        // coins_x_in:vector<Coin<X>>,
        coins_x_in:Coin<X>,
        z_min_out: u64,
        dex_info:&mut Dex_Info,
        ctx:&mut TxContext
    ): (u64, Coin<Z>) {
        // let coin_x = split_and_keep_coin(x_in,coins_x_in,ctx);
        let coin_y = get_intermediate_output<X, Y>(first_is_x_to_y, coins_x_in,dex_info,ctx);
        let coins_y_out = coin::value(&coin_y);
        let coin_z = get_intermediate_output<Y, Z>(second_is_y_to_z, coin_y,dex_info,ctx);

        let coin_z_amt = coin::value(&coin_z);

        assert!(coin_z_amt >= z_min_out, E_OUTPUT_LESS_THAN_MIN);
        // deposit coins z
        // transfer::public_transfer(coin_z,sender_addr);

        add_swap_event_internal<X, Y>(x_in, 0, 0, coins_y_out,dex_info,ctx);
        add_swap_event_internal<Y, Z>(coins_y_out, 0, 0, coin_z_amt,dex_info,ctx);
        (coin_z_amt, coin_z)
    }

    fun get_intermediate_output<X, Y>(is_x_to_y: bool,
                                      x_in: Coin<X>,
                                      dex_info:&mut Dex_Info,
                                      ctx:&mut TxContext): Coin<Y> {
        if (is_x_to_y) {
            let pool = get_pool<X,Y>(dex_info);
            let (x_out, y_out) = swap::swap_exact_x_to_y_direct<X, Y>(x_in,pool,ctx);
            coin::destroy_zero(x_out);
            y_out
        }
        else {
            let pool = get_pool<Y,X>(dex_info);
            let (y_out, x_out) = swap::swap_exact_y_to_x_direct<Y, X>(x_in,pool,ctx);
            coin::destroy_zero(x_out);
            y_out
        }
    }


}
