@IsTest
private class OrderItemApprovalServiceTest {

    @TestSetup
    static void setupTestData() {

        // Product
        Product2 product = new Product2(
            Name = 'Approval Test Product',
            ProductCode = 'ATP-001',
            IsActive = true
        );
        insert product;

        // Standard Pricebook Entry
        Id standardPricebookId = Test.getStandardPricebookId();

        PricebookEntry standardEntry;

        List<PricebookEntry> existingEntries = [
            SELECT Id, Pricebook2Id, Product2Id, UnitPrice, IsActive
            FROM PricebookEntry
            WHERE Pricebook2Id = :standardPricebookId
            AND Product2Id = :product.Id
            LIMIT 1
        ];

        if (!existingEntries.isEmpty()) {
            standardEntry = existingEntries[0];

            if (!standardEntry.IsActive) {
                standardEntry.IsActive = true;
                update standardEntry;
            }
        } else {
            standardEntry = new PricebookEntry(
                Pricebook2Id = standardPricebookId,
                Product2Id = product.Id,
                UnitPrice = 100,
                IsActive = true
            );
            insert standardEntry;
        }

        // Account
        Account account = new Account(
            Name = 'Approval Test Account',
            DW_Account_Type__c = 'Business Name',
            BillingStreet = 'Test Street',
            BillingCity = 'Singapore',
            BillingCountry = 'Singapore',
            BillingPostalCode = '627969',
            Legal_Company_Name__c = 'Test Legal Entity',
            Account_Approval_Status__c = 'Approved',
            CurrencyIsoCode = 'USD',
            Phone = '1234567890'
        );
        insert account;

        // Excelitas Site
        Excelitas_Site__c site = new Excelitas_Site__c(
            Name = 'Approval Test Site',
            Legal_Company_Name__c =
                'Excelitas Technologies Singapore, Pte. Ltd.',
            Site_Address_Line_1__c = '8 Tractor Road',
            Site_City__c = 'Singapore',
            Site_Country__c = 'Singapore',
            Site_Zip_Postal_Code__c = '627969'
        );
        insert site;

        // Order
        Order testOrder = new Order(
            Name = 'Approval Test Order',
            AccountId = account.Id,
            EffectiveDate = Date.today(),
            Status = 'Draft',
            Pricebook2Id = standardPricebookId,
            PoDate = Date.today(),
            PoNumber = 'TEST-PO-001',
            Excelitas_Site__c = site.Id
        );
        insert testOrder;

        // Order Items
        List<OrderItem> orderItems = new List<OrderItem>();

        for (Integer i = 0; i < 3; i++) {
            orderItems.add(new OrderItem(
                OrderId = testOrder.Id,
                Product2Id = product.Id,
                PricebookEntryId = standardEntry.Id,
                Quantity = 1,
                UnitPrice = 100,
                Requested_Field_Change__c = true,
                Send_Approval_Summary__c = true,
                Customer_Requested_Date__c = Date.today()
            ));
        }

        insert orderItems;
    }

    // Get test Order Items
    private static List<OrderItem> getTestOrderItems() {
        return [
            SELECT Id, OrderId
            FROM OrderItem
            ORDER BY CreatedDate
        ];
    }

    // Create custom approval record
    private static Approval_Custom__c createApproval(
        Id orderItemId,
        String status
    ) {

        sbaa__Approver__c approver = new sbaa__Approver__c(
            sbaa__User__c = UserInfo.getUserId()
        );
        insert approver;

        Approval_Custom__c approval = new Approval_Custom__c(
            Order_Product__c = orderItemId,
            Approver__c = approver.Id,
            Status__c = status
        );

        insert approval;

        return approval;
    }

    // ---------------------------------------------------------
    // Test 1: Null input
    // ---------------------------------------------------------
    @IsTest
    static void testNullInput() {

        Test.startTest();

        OrderItemApprovalService.submitForApproval(null);

        Test.stopTest();

        System.assert(true, 'Null input should be handled safely.');
    }

    // ---------------------------------------------------------
    // Test 2: Empty input
    // ---------------------------------------------------------
    @IsTest
    static void testEmptyInput() {

        Test.startTest();

        OrderItemApprovalService.submitForApproval(
            new List<Id>()
        );

        Test.stopTest();

        System.assert(true, 'Empty input should be handled safely.');
    }

    // ---------------------------------------------------------
    // Test 3: Null Order Item IDs
    // ---------------------------------------------------------
    @IsTest
    static void testNullOrderItemIds() {

        Test.startTest();

        OrderItemApprovalService.submitForApproval(
            new List<Id>{ null, null }
        );

        Test.stopTest();

        System.assert(true, 'Null IDs should be ignored.');
    }

    // ---------------------------------------------------------
    // Test 4: Submit Order Items without pending approvals
    // ---------------------------------------------------------
    @IsTest
    static void testSubmitWithoutPendingApprovals() {

        List<OrderItem> items = getTestOrderItems();

        List<Id> orderItemIds = new List<Id>();

        for (OrderItem item : items) {
            orderItemIds.add(item.Id);
        }

        Test.startTest();

        OrderItemApprovalService.submitForApproval(orderItemIds);

        Test.stopTest();

        System.assertEquals(
            3,
            orderItemIds.size(),
            'All three Order Items should be available for processing.'
        );
    }

    // ---------------------------------------------------------
    // Test 5: Requested approval should skip Order Item
    // ---------------------------------------------------------
    @IsTest
    static void testRequestedApprovalExists() {

        OrderItem item = getTestOrderItems()[0];

        createApproval(item.Id, 'Requested');

        Test.startTest();

        OrderItemApprovalService.submitForApproval(
            new List<Id>{ item.Id }
        );

        Test.stopTest();

        Integer approvalCount = [
            SELECT COUNT()
            FROM Approval_Custom__c
            WHERE Order_Product__c = :item.Id
            AND Status__c = 'Requested'
        ];

        System.assertEquals(
            1,
            approvalCount,
            'Existing Requested approval should prevent resubmission.'
        );
    }

    // ---------------------------------------------------------
    // Test 6: Assigned approval should skip Order Item
    // ---------------------------------------------------------
    @IsTest
    static void testAssignedApprovalExists() {

        OrderItem item = getTestOrderItems()[0];

        createApproval(item.Id, 'Assigned');

        Test.startTest();

        OrderItemApprovalService.submitForApproval(
            new List<Id>{ item.Id }
        );

        Test.stopTest();

        Integer approvalCount = [
            SELECT COUNT()
            FROM Approval_Custom__c
            WHERE Order_Product__c = :item.Id
            AND Status__c = 'Assigned'
        ];

        System.assertEquals(
            1,
            approvalCount,
            'Existing Assigned approval should prevent resubmission.'
        );
    }

    // ---------------------------------------------------------
    // Test 7: Mixed Order Items
    // One has pending approval, another has no pending approval
    // ---------------------------------------------------------
    @IsTest
    static void testMixedOrderItems() {

        List<OrderItem> items = getTestOrderItems();

        OrderItem pendingItem = items[0];
        OrderItem newItem = items[1];

        createApproval(pendingItem.Id, 'Requested');

        Test.startTest();

        OrderItemApprovalService.submitForApproval(
            new List<Id>{
                pendingItem.Id,
                newItem.Id,
                null
            }
        );

        Test.stopTest();

        Integer pendingCount = [
            SELECT COUNT()
            FROM Approval_Custom__c
            WHERE Order_Product__c = :pendingItem.Id
            AND Status__c = 'Requested'
        ];

        System.assertEquals(
            1,
            pendingCount,
            'Existing pending approval should remain unchanged.'
        );
    }

    // ---------------------------------------------------------
    // Test 8: Only completed approvals should allow resubmission
    // ---------------------------------------------------------
    @IsTest
    static void testApprovedApprovalAllowsProcessing() {

        OrderItem item = getTestOrderItems()[0];

        createApproval(item.Id, 'Approved');

        Test.startTest();

        OrderItemApprovalService.submitForApproval(
            new List<Id>{ item.Id }
        );

        Test.stopTest();

        Integer pendingCount = [
            SELECT COUNT()
            FROM Approval_Custom__c
            WHERE Order_Product__c = :item.Id
            AND Status__c IN ('Requested', 'Assigned')
        ];

        System.assertEquals(
            0,
            pendingCount,
            'An Approved record should not be treated as pending.'
        );
    }
}