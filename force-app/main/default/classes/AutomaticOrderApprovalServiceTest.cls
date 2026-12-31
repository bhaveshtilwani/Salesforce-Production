@IsTest
private class AutomaticOrderApprovalServiceTest {

    // =========================================================
    // TEST DATA SETUP
    // =========================================================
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

        // Order Item
        OrderItem orderItem = new OrderItem(
            OrderId = testOrder.Id,
            Product2Id = product.Id,
            PricebookEntryId = standardEntry.Id,
            Quantity = 1,
            UnitPrice = 100,
            Requested_Field_Change__c = true,
            Send_Approval_Summary__c = true,
            Customer_Requested_Date__c = Date.today()
        );
        insert orderItem;
    }

    // =========================================================
    // HELPER METHODS
    // =========================================================

    private static OrderItem getTestOrderItem() {
        return [
            SELECT Id, OrderId, Requested_Field_Change__c
            FROM OrderItem
            LIMIT 1
        ];
    }

    // Update only the required field.
    private static void updateOrderItem(OrderItem item) {

        OrderItem updateRecord = new OrderItem(
            Id = item.Id,
            Requested_Field_Change__c =
                item.Requested_Field_Change__c
        );

        Database.SaveResult result = Database.update(
            updateRecord,
            false
        );

        if (!result.isSuccess()) {

            String errorMessage = '';

            for (Database.Error err : result.getErrors()) {
                errorMessage +=
                    'Message: ' + err.getMessage() +
                    ' | Fields: ' + String.join(err.getFields(), ', ') +
                    ' | Status: ' + err.getStatusCode() + '\n';
            }

            System.assert(
                result.isSuccess(),
                'OrderItem update failed: ' + errorMessage
            );
        }
    }

    // Create Approval Custom record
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

    // =========================================================
    // TEST 1: NULL REQUEST LIST
    // =========================================================
    @IsTest
    static void testNullRequests() {

        Test.startTest();
        AutomaticOrderApprovalService.submitForApproval(null);
        Test.stopTest();

        System.assert(true);
    }

    // =========================================================
    // TEST 2: EMPTY REQUEST LIST
    // =========================================================
    @IsTest
    static void testEmptyRequests() {

        Test.startTest();

        AutomaticOrderApprovalService.submitForApproval(
            new List<AutomaticOrderApprovalService.Request>()
        );

        Test.stopTest();

        System.assert(true);
    }

    // =========================================================
    // TEST 3: NULL REQUEST RECORD
    // =========================================================
    @IsTest
    static void testNullRequestRecord() {

        List<AutomaticOrderApprovalService.Request> requests =
            new List<AutomaticOrderApprovalService.Request>();

        requests.add(null);

        Test.startTest();

        AutomaticOrderApprovalService.submitForApproval(requests);

        Test.stopTest();

        System.assert(true);
    }

    // =========================================================
    // TEST 4: APPROVED APPROVAL RESETS FLAG
    // =========================================================
    @IsTest
    static void testApprovedApprovalResetsFlag() {

        OrderItem item = getTestOrderItem();

        Approval_Custom__c approval = createApproval(
            item.Id,
            'Approved'
        );

        AutomaticOrderApprovalService.Request request =
            new AutomaticOrderApprovalService.Request();

        request.approvalCustomId = approval.Id;

        Test.startTest();

        AutomaticOrderApprovalService.submitForApproval(
            new List<AutomaticOrderApprovalService.Request>{ request }
        );

        Test.stopTest();

        item = [
            SELECT Requested_Field_Change__c
            FROM OrderItem
            WHERE Id = :item.Id
        ];

        System.assertEquals(false, item.Requested_Field_Change__c);
    }

    // =========================================================
    // TEST 5: REJECTED APPROVAL RESETS FLAG
    // =========================================================
    @IsTest
    static void testRejectedApprovalResetsFlag() {

        OrderItem item = getTestOrderItem();

        Approval_Custom__c approval = createApproval(
            item.Id,
            'Rejected'
        );

        AutomaticOrderApprovalService.Request request =
            new AutomaticOrderApprovalService.Request();

        request.approvalCustomId = approval.Id;

        Test.startTest();

        AutomaticOrderApprovalService.submitForApproval(
            new List<AutomaticOrderApprovalService.Request>{ request }
        );

        Test.stopTest();

        item = [
            SELECT Requested_Field_Change__c
            FROM OrderItem
            WHERE Id = :item.Id
        ];

        System.assertEquals(false, item.Requested_Field_Change__c);
    }

    // =========================================================
    // TEST 6: PENDING APPROVAL PREVENTS FLAG RESET
    // =========================================================
    @IsTest
    static void testPendingApprovalPreventsFlagReset() {

        OrderItem item = getTestOrderItem();

        Approval_Custom__c completedApproval = createApproval(
            item.Id,
            'Approved'
        );

        createApproval(item.Id, 'Requested');

        AutomaticOrderApprovalService.Request request =
            new AutomaticOrderApprovalService.Request();

        request.approvalCustomId = completedApproval.Id;

        Test.startTest();

        AutomaticOrderApprovalService.submitForApproval(
            new List<AutomaticOrderApprovalService.Request>{ request }
        );

        Test.stopTest();

        item = [
            SELECT Requested_Field_Change__c
            FROM OrderItem
            WHERE Id = :item.Id
        ];

        System.assertEquals(true, item.Requested_Field_Change__c);
    }

    // =========================================================
    // TEST 7: REQUESTED APPROVAL DOES NOT RESET FLAG
    // =========================================================
    @IsTest
    static void testRequestedApprovalDoesNotResetFlag() {

        OrderItem item = getTestOrderItem();

        Approval_Custom__c approval = createApproval(
            item.Id,
            'Requested'
        );

        AutomaticOrderApprovalService.Request request =
            new AutomaticOrderApprovalService.Request();

        request.approvalCustomId = approval.Id;

        Test.startTest();

        AutomaticOrderApprovalService.submitForApproval(
            new List<AutomaticOrderApprovalService.Request>{ request }
        );

        Test.stopTest();

        item = [
            SELECT Requested_Field_Change__c
            FROM OrderItem
            WHERE Id = :item.Id
        ];

        System.assertEquals(true, item.Requested_Field_Change__c);
    }

    // =========================================================
    // TEST 8: ORDER UPDATE WITH REQUESTED APPROVAL
    // =========================================================
    @IsTest
    static void testOrderUpdateWithRequestedApproval() {

        OrderItem item = getTestOrderItem();

        createApproval(item.Id, 'Requested');

        AutomaticOrderApprovalService.Request request =
            new AutomaticOrderApprovalService.Request();

        request.orderId = item.OrderId;

        Test.startTest();

        AutomaticOrderApprovalService.submitForApproval(
            new List<AutomaticOrderApprovalService.Request>{ request }
        );

        Test.stopTest();

        System.assertEquals(
            1,
            [
                SELECT COUNT()
                FROM Approval_Custom__c
                WHERE Order_Product__c = :item.Id
                AND Status__c = 'Requested'
            ]
        );
    }

    // =========================================================
    // TEST 9: ORDER UPDATE WITH ASSIGNED APPROVAL
    // =========================================================
    @IsTest
    static void testOrderUpdateWithAssignedApproval() {

        OrderItem item = getTestOrderItem();

        createApproval(item.Id, 'Assigned');

        AutomaticOrderApprovalService.Request request =
            new AutomaticOrderApprovalService.Request();

        request.orderId = item.OrderId;

        Test.startTest();

        AutomaticOrderApprovalService.submitForApproval(
            new List<AutomaticOrderApprovalService.Request>{ request }
        );

        Test.stopTest();

        System.assertEquals(
            1,
            [
                SELECT COUNT()
                FROM Approval_Custom__c
                WHERE Order_Product__c = :item.Id
                AND Status__c = 'Assigned'
            ]
        );
    }

    // =========================================================
    // TEST 10: NO CHANGED ORDER ITEMS
    // =========================================================
    @IsTest
    static void testOrderUpdateWithoutChangedItems() {

        OrderItem item = getTestOrderItem();

        item.Requested_Field_Change__c = false;
        updateOrderItem(item);

        AutomaticOrderApprovalService.Request request =
            new AutomaticOrderApprovalService.Request();

        request.orderId = item.OrderId;

        Test.startTest();

        AutomaticOrderApprovalService.submitForApproval(
            new List<AutomaticOrderApprovalService.Request>{ request }
        );

        Test.stopTest();

        item = [
            SELECT Requested_Field_Change__c
            FROM OrderItem
            WHERE Id = :item.Id
        ];

        System.assertEquals(false, item.Requested_Field_Change__c);
    }

    // =========================================================
    // TEST 11: REQUESTED PRICE CHANGE RESUBMISSION
    // =========================================================
    @IsTest
    static void testRequestedPriceChangedResubmission() {

        OrderItem item = getTestOrderItem();

        AutomaticOrderApprovalService.Request request =
            new AutomaticOrderApprovalService.Request();

        request.orderItemId = item.Id;
        request.requestedPriceChanged = true;

        Test.startTest();

        AutomaticOrderApprovalService.submitForApproval(
            new List<AutomaticOrderApprovalService.Request>{ request }
        );

        Test.stopTest();

        item = [
            SELECT Requested_Field_Change__c
            FROM OrderItem
            WHERE Id = :item.Id
        ];

        System.assertEquals(true, item.Requested_Field_Change__c);
    }

    // =========================================================
    // TEST 12: INITIAL ORDER SUBMISSION
    // =========================================================
    @IsTest
    static void testInitialOrderSubmission() {

        OrderItem item = getTestOrderItem();

        AutomaticOrderApprovalService.Request request =
            new AutomaticOrderApprovalService.Request();

        request.orderId = item.OrderId;

        Test.startTest();

        AutomaticOrderApprovalService.submitForApproval(
            new List<AutomaticOrderApprovalService.Request>{ request }
        );

        Test.stopTest();

        item = [
            SELECT Requested_Field_Change__c
            FROM OrderItem
            WHERE Id = :item.Id
        ];

        System.assertEquals(true, item.Requested_Field_Change__c);
    }

    // =========================================================
    // TEST 13: MULTIPLE REQUEST TYPES
    // =========================================================
    @IsTest
    static void testMultipleRequestTypes() {

        OrderItem item = getTestOrderItem();

        Approval_Custom__c approval = createApproval(
            item.Id,
            'Approved'
        );

        AutomaticOrderApprovalService.Request approvalRequest =
            new AutomaticOrderApprovalService.Request();

        approvalRequest.approvalCustomId = approval.Id;

        AutomaticOrderApprovalService.Request orderRequest =
            new AutomaticOrderApprovalService.Request();

        orderRequest.orderId = item.OrderId;

        Test.startTest();

        AutomaticOrderApprovalService.submitForApproval(
            new List<AutomaticOrderApprovalService.Request>{
                approvalRequest,
                orderRequest
            }
        );

        Test.stopTest();

        item = [
            SELECT Requested_Field_Change__c
            FROM OrderItem
            WHERE Id = :item.Id
        ];

        System.assertEquals(false, item.Requested_Field_Change__c);
    }
}